import Foundation

public enum SourceDisplayCategory: Equatable, Hashable, Sendable {
    case web
    case document
    case app
}

public enum LocalDocumentFormat {
    /// Common text and document file extensions (lowercase, without leading dot)
    /// mapped to uppercase display labels.
    public static let extensionToDisplayLabel: [String: String] = [
        // E-books and reading documents
        "pdf": "PDF",
        "epub": "EPUB",
        "mobi": "MOBI",
        "azw3": "AZW3",
        "fb2": "FB2",
        "djvu": "DJVU",
        // Plain text, markup, and office documents
        "txt": "TXT",
        "text": "TXT",
        "md": "MD",
        "markdown": "MD",
        "mkd": "MD",
        "tex": "TEX",
        "latex": "TEX",
        "rtf": "RTF",
        "doc": "DOC",
        "docx": "DOCX",
        "pages": "PAGES",
        "org": "ORG",
        "rst": "RST",
        "adoc": "ADOC",
        "asciidoc": "ADOC",
        "html": "HTML",
        "htm": "HTML",
        "xhtml": "HTML",
        // Structured text and data
        "csv": "CSV",
        "tsv": "TSV",
        "json": "JSON",
        "yaml": "YAML",
        "yml": "YAML",
        "toml": "TOML",
        "xml": "XML",
        // Common source code text
        "swift": "SWIFT",
        "py": "PY",
        "js": "JS",
        "jsx": "JSX",
        "ts": "TS",
        "tsx": "TSX",
        "go": "GO",
        "rs": "RS",
        "java": "JAVA",
        "kt": "KT",
        "kts": "KTS",
        "c": "C",
        "cc": "CC",
        "cpp": "CPP",
        "cxx": "CXX",
        "h": "H",
        "hpp": "HPP",
        "m": "M",
        "mm": "MM",
        "rb": "RB",
        "php": "PHP",
        "sh": "SH",
        "zsh": "ZSH",
        "bash": "BASH",
        "sql": "SQL",
        "css": "CSS",
        "scss": "SCSS",
        "less": "LESS",
        "ini": "INI",
        "conf": "CONF",
        "log": "LOG"
    ]

    /// High-confidence document extension subset for open-file inspection (`proc_pidinfo`):
    /// excludes runtime/internal files frequently held open by apps (.log, .json, .xml, .sql, .js, .css, etc.).
    public static let processInspectableExtensions: Set<String> = [
        "pdf", "epub", "mobi", "azw3", "fb2", "djvu",
        "txt", "text", "md", "markdown", "mkd",
        "tex", "latex", "rtf", "doc", "docx", "pages",
        "org", "rst", "adoc", "asciidoc"
    ]

    public static func normalizedExtension(forFilePath filePath: String?) -> String? {
        guard let raw = filePath?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        let ext = (raw as NSString).pathExtension
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return ext.isEmpty ? nil : ext
    }

    public static func displayLabel(forFilePath filePath: String?) -> String? {
        guard let ext = normalizedExtension(forFilePath: filePath) else {
            return nil
        }
        return extensionToDisplayLabel[ext]
    }

    public static func isPDF(filePath: String?) -> Bool {
        normalizedExtension(forFilePath: filePath) == "pdf"
    }
}
