import AppKit
import CoreGraphics
import Foundation

enum FileCreatorError: LocalizedError {
    case unknownType
    case templateUnavailable(String)
    case archiveFailed

    var errorDescription: String? {
        switch self {
        case .unknownType:
            return "无法识别要创建的文件类型。"
        case .templateUnavailable(let type):
            return "当前没有可用的 \(type) 空白模板。"
        case .archiveFailed:
            return "生成 Office 文档时压缩失败。"
        }
    }
}

final class FileCreator {
    private let fileManager = FileManager.default

    func create(typeID: String, in directory: URL, types: [FileType]) throws -> URL {
        guard let type = types.first(where: { $0.id == typeID }) else {
            throw FileCreatorError.unknownType
        }

        let destination = uniqueURL(for: type, in: directory)

        switch type.id {
        case "txt", "md":
            try Data().write(to: destination, options: .atomic)
        case "rtf":
            try Data("{\\rtf1\\ansi\\deff0 {\\fonttbl {\\f0 Helvetica;}}\\f0\\fs24 }".utf8)
                .write(to: destination, options: .atomic)
        case "plist":
            try Data("""
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "https://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict/>
            </plist>
            """.utf8).write(to: destination, options: .atomic)
        case "xml":
            try Data("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<root/>\n".utf8)
                .write(to: destination, options: .atomic)
        case "py":
            try writeScript("#!/usr/bin/env python3\n", to: destination)
        case "rb":
            try writeScript("#!/usr/bin/env ruby\n", to: destination)
        case "sh":
            try writeScript("#!/bin/zsh\n", to: destination)
        case "psd":
            try minimalPSD().write(to: destination, options: .atomic)
        case "ai":
            try blankPDF().write(to: destination, options: .atomic)
        case "docx":
            try createDOCX(at: destination)
        case "xlsx":
            if !copyWPSTemplate(named: "newfile.xlsx", to: destination) {
                try createXLSX(at: destination)
            }
        case "pptx":
            if !copyWPSTemplate(named: "newfile.pptx", to: destination) {
                try createPPTX(at: destination)
            }
        case "doc":
            if !copyWPSTemplate(named: "newfile.doc", to: destination) {
                try Data("{\\rtf1\\ansi\\deff0 {\\fonttbl {\\f0 Helvetica;}}\\f0\\fs24 }".utf8)
                    .write(to: destination, options: .atomic)
            }
        case "xls":
            if !copyWPSTemplate(named: "secdoctemplate.xls", to: destination) {
                try spreadsheetML().write(to: destination, options: .atomic)
            }
        case "ppt":
            guard copyWPSTemplate(named: "secdoctemplate.ppt", to: destination) else {
                throw FileCreatorError.templateUnavailable("PPT")
            }
        case "wps":
            guard copyWPSTemplate(named: "newfile.wps", to: destination) else {
                throw FileCreatorError.templateUnavailable("WPS")
            }
        case "et":
            guard copyWPSTemplate(named: "newfile.et", to: destination) else {
                throw FileCreatorError.templateUnavailable("WPS ET")
            }
        case "dps":
            guard copyWPSTemplate(named: "newfile.dps", to: destination) else {
                throw FileCreatorError.templateUnavailable("WPS DPS")
            }
        default:
            throw FileCreatorError.unknownType
        }

        return destination
    }

    private func uniqueURL(for type: FileType, in directory: URL) -> URL {
        var index = 1
        while true {
            let suffix = index == 1 ? "" : " \(index)"
            let candidate = directory
                .appendingPathComponent(type.baseName + suffix)
                .appendingPathExtension(type.extension)
            if !fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
            index += 1
        }
    }

    private func writeScript(_ text: String, to url: URL) throws {
        try Data(text.utf8).write(to: url, options: .atomic)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    private func copyWPSTemplate(named name: String, to destination: URL) -> Bool {
        let roots = [
            "/Applications/wpsoffice.app/Contents/Resources/office6/mui/zh_CN/templates",
            "/Applications/wpsoffice.app/Contents/Resources/office6/mui/default/templates"
        ]
        for root in roots {
            let source = URL(fileURLWithPath: root, isDirectory: true).appendingPathComponent(name)
            if fileManager.fileExists(atPath: source.path) {
                do {
                    try fileManager.copyItem(at: source, to: destination)
                    return true
                } catch {
                    return false
                }
            }
        }
        return false
    }

    private func minimalPSD() -> Data {
        var bytes = Data()
        bytes.append(contentsOf: [0x38, 0x42, 0x50, 0x53]) // 8BPS
        bytes.append(contentsOf: [0x00, 0x01])
        bytes.append(contentsOf: [UInt8](repeating: 0, count: 6))
        bytes.append(contentsOf: [0x00, 0x03]) // RGB channels
        bytes.append(contentsOf: [0x00, 0x00, 0x00, 0x01]) // height
        bytes.append(contentsOf: [0x00, 0x00, 0x00, 0x01]) // width
        bytes.append(contentsOf: [0x00, 0x08]) // depth
        bytes.append(contentsOf: [0x00, 0x03]) // RGB
        bytes.append(contentsOf: [UInt8](repeating: 0, count: 12)) // empty sections
        bytes.append(contentsOf: [0x00, 0x00]) // raw compression
        bytes.append(contentsOf: [0xff, 0xff, 0xff]) // one white pixel
        return bytes
    }

    private func blankPDF() throws -> Data {
        let output = NSMutableData()
        guard let consumer = CGDataConsumer(data: output as CFMutableData) else {
            throw FileCreatorError.templateUnavailable("AI")
        }
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let context = CGContext(consumer: consumer, mediaBox: &box, nil) else {
            throw FileCreatorError.templateUnavailable("AI")
        }
        context.beginPDFPage(nil)
        context.setFillColor(NSColor.white.cgColor)
        context.fill(box)
        context.endPDFPage()
        context.closePDF()
        return output as Data
    }

    private func spreadsheetML() -> Data {
        Data("""
        <?xml version="1.0"?>
        <?mso-application progid="Excel.Sheet"?>
        <Workbook xmlns="urn:schemas-microsoft-com:office:spreadsheet"
          xmlns:ss="urn:schemas-microsoft-com:office:spreadsheet">
          <Worksheet ss:Name="Sheet1"><Table/></Worksheet>
        </Workbook>
        """.utf8)
    }

    private func createDOCX(at destination: URL) throws {
        try createZip(files: [
            "[Content_Types].xml": """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
              <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
              <Default Extension="xml" ContentType="application/xml"/>
              <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
            </Types>
            """,
            "_rels/.rels": """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
              <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
            </Relationships>
            """,
            "word/document.xml": """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:p/><w:sectPr/></w:body></w:document>
            """
        ], at: destination)
    }

    private func createXLSX(at destination: URL) throws {
        try createZip(files: [
            "[Content_Types].xml": """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
              <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
              <Default Extension="xml" ContentType="application/xml"/>
              <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
              <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
            </Types>
            """,
            "_rels/.rels": """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
              <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
            </Relationships>
            """,
            "xl/workbook.xml": """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets></workbook>
            """,
            "xl/_rels/workbook.xml.rels": """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>
            """,
            "xl/worksheets/sheet1.xml": """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData/></worksheet>
            """
        ], at: destination)
    }

    private func createPPTX(at destination: URL) throws {
        try createZip(files: [
            "[Content_Types].xml": """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
              <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
              <Default Extension="xml" ContentType="application/xml"/>
              <Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>
            </Types>
            """,
            "_rels/.rels": """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/></Relationships>
            """,
            "ppt/presentation.xml": """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"><p:sldIdLst/><p:sldSz cx="12192000" cy="6858000"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>
            """
        ], at: destination)
    }

    private func createZip(files: [String: String], at destination: URL) throws {
        let temp = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let archive = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("zip")
        defer {
            try? fileManager.removeItem(at: temp)
            try? fileManager.removeItem(at: archive)
        }
        try fileManager.createDirectory(at: temp, withIntermediateDirectories: true)
        for (relativePath, content) in files {
            let fileURL = temp.appendingPathComponent(relativePath)
            try fileManager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(content.utf8).write(to: fileURL)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.arguments = ["-q", "-r", archive.path, "."]
        process.currentDirectoryURL = temp
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw FileCreatorError.archiveFailed }
        try Data(contentsOf: archive).write(to: destination, options: .atomic)
    }
}
