import CoreGraphics
import Foundation
import ImageIO
import Testing

@Suite("App Icon Packaging")
struct AppIconPackagingTests {
    private static var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // AppLocalizationTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
    }

    private struct RGBABuffer {
        let width: Int
        let height: Int
        let bytes: [UInt8]

        func alpha(x: Int, y: Int) -> UInt8 {
            precondition(x >= 0 && x < width && y >= 0 && y < height)
            return bytes[(y * width + x) * 4 + 3]
        }
    }

    private struct ProcessResult {
        let exitCode: Int32
        let combinedOutput: String
    }

    private static func decodeRGBA(_ image: CGImage) throws -> RGBABuffer {
        let width = image.width
        let height = image.height
        let bytesPerRow = width * 4
        var bytes = [UInt8](repeating: 0, count: height * bytesPerRow)
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue

        let rendered: Bool = bytes.withUnsafeMutableBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: colorSpace,
                      bitmapInfo: bitmapInfo
                  ) else {
                return false
            }
            context.clear(CGRect(x: 0, y: 0, width: width, height: height))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        try #require(rendered, "Failed to render CGImage into sRGB RGBA buffer")
        return RGBABuffer(width: width, height: height, bytes: bytes)
    }

    private static func writeSolidPNG(width: Int, height: Int, to url: URL) throws {
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        let context = try #require(
            CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            )
        )
        context.setFillColor(CGColor(srgbRed: 0.1, green: 0.4, blue: 0.25, alpha: 1.0))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, image, nil)
        try #require(CGImageDestinationFinalize(destination), "Failed to write solid PNG to \(url.path)")
    }

    private static func runGeneratorScript(arguments: [String]) throws -> ProcessResult {
        let scriptURL = Self.repositoryRoot
            .appendingPathComponent("scripts", isDirectory: true)
            .appendingPathComponent("generate-app-icon.sh", isDirectory: false)

        let process = Process()
        process.executableURL = scriptURL
        process.arguments = arguments
        process.currentDirectoryURL = Self.repositoryRoot

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        let output = String(data: data, encoding: .utf8) ?? ""
        return ProcessResult(exitCode: process.terminationStatus, combinedOutput: output)
    }

    private static func validateICNSFile(at url: URL) throws -> CGImage {
        let data = try Data(contentsOf: url)
        #expect(data.count >= 4, "ICNS file too small at \(url.path)")
        let magic = String(decoding: data.prefix(4), as: UTF8.self)
        #expect(magic == "icns", "Expected 'icns' magic header, got '\(magic)'")

        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let count = CGImageSourceGetCount(source)
        #expect(count >= 6, "Expected at least 6 representations in ICNS, found \(count)")

        var image1024: CGImage?
        for index in 0..<count {
            if let candidate = CGImageSourceCreateImageAtIndex(source, index, nil),
               candidate.width == 1024,
               candidate.height == 1024 {
                image1024 = candidate
                break
            }
        }
        return try #require(image1024, "Expected a 1024x1024 representation in ICNS at \(url.path)")
    }

    private static func validateBrandLogoPNG(at url: URL) throws {
        try #require(
            FileManager.default.fileExists(atPath: url.path),
            "Missing BrandLogo.png at \(url.path)"
        )

        let imageSource = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let typeIdentifier = CGImageSourceGetType(imageSource) as String?
        #expect(typeIdentifier == "public.png", "Expected public.png at \(url.path), got \(typeIdentifier ?? "<nil>")")

        let image = try #require(CGImageSourceCreateImageAtIndex(imageSource, 0, nil))
        #expect(image.width == 256, "Expected BrandLogo width 256, got \(image.width)")
        #expect(image.height == 256, "Expected BrandLogo height 256, got \(image.height)")

        let buffer = try Self.decodeRGBA(image)
        let opaquePoints = [
            (0, 0),
            (255, 0),
            (0, 255),
            (255, 255),
            (128, 128)
        ]
        for (x, y) in opaquePoints {
            #expect(
                buffer.alpha(x: x, y: y) == 255,
                "Expected opaque BrandLogo pixel at (\(x), \(y)), got alpha \(buffer.alpha(x: x, y: y))"
            )
        }
    }

    private static func fileSnapshot(at url: URL) throws -> (data: Data, modificationDate: Date?) {
        let data = try Data(contentsOf: url)
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let modificationDate = attributes[.modificationDate] as? Date
        return (data, modificationDate)
    }

    @Test("AppSupport/AppIconSource.png exists and is a 1024x1024 PNG")
    func appIconSourcePNGExistsAndIs1024Square() throws {
        let sourceURL = Self.repositoryRoot
            .appendingPathComponent("AppSupport", isDirectory: true)
            .appendingPathComponent("AppIconSource.png", isDirectory: false)

        try #require(
            FileManager.default.fileExists(atPath: sourceURL.path),
            "Missing AppIconSource.png at \(sourceURL.path)"
        )

        let imageSource = try #require(CGImageSourceCreateWithURL(sourceURL as CFURL, nil))
        let typeIdentifier = CGImageSourceGetType(imageSource) as String?
        #expect(typeIdentifier == "public.png")

        let image = try #require(CGImageSourceCreateImageAtIndex(imageSource, 0, nil))
        #expect(image.width == 1024)
        #expect(image.height == 1024)
    }

    @Test("Pre-generated AppSupport/AppIcon.icns is valid multi-resolution with transparent margins")
    func pregeneratedAppIconICNSIsValidMultiResolutionWithTransparentMargins() throws {
        let icnsURL = Self.repositoryRoot
            .appendingPathComponent("AppSupport", isDirectory: true)
            .appendingPathComponent("AppIcon.icns", isDirectory: false)

        try #require(
            FileManager.default.fileExists(atPath: icnsURL.path),
            "Missing AppIcon.icns at \(icnsURL.path)"
        )

        let image1024 = try Self.validateICNSFile(at: icnsURL)
        let buffer = try Self.decodeRGBA(image1024)

        #expect(buffer.alpha(x: 0, y: 0) == 0)
        #expect(buffer.alpha(x: 1023, y: 0) == 0)
        #expect(buffer.alpha(x: 0, y: 1023) == 0)
        #expect(buffer.alpha(x: 1023, y: 1023) == 0)
        #expect(buffer.alpha(x: 512, y: 512) == 255)
    }

    @Test("generate-app-icon.sh produces valid ICNS and 1024x1024 preview with downward shadow")
    func generateAppIconScriptProducesValidICNSAndPreviewWithDownwardShadow() throws {
        let scriptURL = Self.repositoryRoot
            .appendingPathComponent("scripts", isDirectory: true)
            .appendingPathComponent("generate-app-icon.sh", isDirectory: false)
        try #require(
            FileManager.default.fileExists(atPath: scriptURL.path),
            "Missing generator script at \(scriptURL.path)"
        )
        #expect(
            FileManager.default.isExecutableFile(atPath: scriptURL.path),
            "Generator script must be executable: \(scriptURL.path)"
        )

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("jh-icon-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let spacedOutputDir = tempRoot.appendingPathComponent("icon out", isDirectory: true)
        let outputICNSURL = spacedOutputDir.appendingPathComponent("AppIcon.icns", isDirectory: false)
        let previewPNGURL = spacedOutputDir.appendingPathComponent("preview.png", isDirectory: false)
        let inputURL = Self.repositoryRoot
            .appendingPathComponent("AppSupport", isDirectory: true)
            .appendingPathComponent("AppIconSource.png", isDirectory: false)

        let result = try Self.runGeneratorScript(arguments: [
            "--input", inputURL.path,
            "--output", outputICNSURL.path,
            "--preview-png", previewPNGURL.path
        ])
        #expect(result.exitCode == 0, "Generator script failed (\(result.exitCode)): \(result.combinedOutput)")

        _ = try Self.validateICNSFile(at: outputICNSURL)

        let previewSource = try #require(CGImageSourceCreateWithURL(previewPNGURL as CFURL, nil))
        #expect((CGImageSourceGetType(previewSource) as String?) == "public.png")
        let previewImage = try #require(CGImageSourceCreateImageAtIndex(previewSource, 0, nil))
        #expect(previewImage.width == 1024)
        #expect(previewImage.height == 1024)

        let buffer = try Self.decodeRGBA(previewImage)

        // Outermost 1 px border must remain completely transparent.
        let borderPoints = [
            (0, 0), (512, 0), (1023, 0),
            (0, 512), (1023, 512),
            (0, 1023), (512, 1023), (1023, 1023)
        ]
        for (x, y) in borderPoints {
            #expect(buffer.alpha(x: x, y: y) == 0, "Expected transparent border pixel at (\(x), \(y))")
        }

        // Center of squircle must be fully opaque.
        #expect(buffer.alpha(x: 512, y: 512) == 255)

        // Downward shadow must appear immediately below squircle (y in 925...955) and exceed top margin (y in 68...98).
        let bottomAlphas = (925...955).map { buffer.alpha(x: 512, y: $0) }
        let topAlphas = (68...98).map { buffer.alpha(x: 512, y: $0) }

        #expect(
            bottomAlphas.contains(where: { $0 > 0 && $0 < 255 }),
            "Expected semi-transparent downward shadow below squircle (y: 925...955)"
        )
        let maxBottomAlpha = bottomAlphas.max() ?? 0
        let maxTopAlpha = topAlphas.max() ?? 0
        #expect(
            maxBottomAlpha > maxTopAlpha,
            "Expected stronger shadow below squircle (\(maxBottomAlpha)) than above squircle (\(maxTopAlpha))"
        )
    }

    @Test("generate-app-icon.sh rejects invalid inputs and unknown flags")
    func generateAppIconScriptRejectsInvalidInputsAndFlags() throws {
        let scriptURL = Self.repositoryRoot
            .appendingPathComponent("scripts", isDirectory: true)
            .appendingPathComponent("generate-app-icon.sh", isDirectory: false)
        try #require(
            FileManager.default.fileExists(atPath: scriptURL.path),
            "Missing generator script at \(scriptURL.path)"
        )

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("jh-icon-invalid-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let undersizedPNG = tempRoot.appendingPathComponent("small-512.png", isDirectory: false)
        try Self.writeSolidPNG(width: 512, height: 512, to: undersizedPNG)

        let nonSquarePNG = tempRoot.appendingPathComponent("nonsquare-1200x1024.png", isDirectory: false)
        try Self.writeSolidPNG(width: 1200, height: 1024, to: nonSquarePNG)

        let missingPNG = tempRoot.appendingPathComponent("does-not-exist.png", isDirectory: false)

        let cases: [(name: String, args: [String], outputURL: URL)] = [
            (
                "unknown flag",
                ["--output", tempRoot.appendingPathComponent("out-unknown.icns").path, "--unknown-flag"],
                tempRoot.appendingPathComponent("out-unknown.icns")
            ),
            (
                "missing input file",
                ["--input", missingPNG.path, "--output", tempRoot.appendingPathComponent("out-missing.icns").path],
                tempRoot.appendingPathComponent("out-missing.icns")
            ),
            (
                "undersized 512x512 input",
                ["--input", undersizedPNG.path, "--output", tempRoot.appendingPathComponent("out-small.icns").path],
                tempRoot.appendingPathComponent("out-small.icns")
            ),
            (
                "non-square 1200x1024 input",
                ["--input", nonSquarePNG.path, "--output", tempRoot.appendingPathComponent("out-nonsquare.icns").path],
                tempRoot.appendingPathComponent("out-nonsquare.icns")
            )
        ]

        for testCase in cases {
            let result = try Self.runGeneratorScript(arguments: testCase.args)
            #expect(
                result.exitCode != 0,
                "Expected non-zero exit code for \(testCase.name), got 0 (output: \(result.combinedOutput))"
            )
            #expect(
                !FileManager.default.fileExists(atPath: testCase.outputURL.path),
                "Expected no output file for \(testCase.name) at \(testCase.outputURL.path)"
            )
        }
    }

    @Test("AppSupport/Info.plist declares CFBundleIconFile as AppIcon")
    func infoPlistDeclaresAppIconFile() throws {
        let infoPlistURL = Self.repositoryRoot
            .appendingPathComponent("AppSupport", isDirectory: true)
            .appendingPathComponent("Info.plist", isDirectory: false)
        let data = try Data(contentsOf: infoPlistURL)
        let plistObject = try PropertyListSerialization.propertyList(
            from: data,
            options: [],
            format: nil
        )
        let plist = try #require(plistObject as? [String: Any])

        #expect(plist["CFBundleIconFile"] as? String == "AppIcon")
    }

    @Test("scripts/bundle-app.sh copies and validates AppIcon.icns before signing")
    func bundleScriptCopiesAndValidatesAppIconICNS() throws {
        let scriptURL = Self.repositoryRoot
            .appendingPathComponent("scripts", isDirectory: true)
            .appendingPathComponent("bundle-app.sh", isDirectory: false)
        let contents = try String(contentsOf: scriptURL, encoding: .utf8)

        let sourceReference = "AppSupport/AppIcon.icns"
        let copyStatement = #"cp "${APP_ICON_FILE}" "${RESOURCES_DIR}/AppIcon.icns""#
        let verifyStatement = #"if [[ ! -f "${RESOURCES_DIR}/AppIcon.icns" ]]; then"#
        let codesignCommand = "codesign --force --deep --sign"

        #expect(contents.contains(sourceReference))
        #expect(contents.contains(#"if [[ ! -f "${APP_ICON_FILE}" ]]; then"#))

        let copyRange = try #require(
            contents.range(of: copyStatement),
            "Expected bundle-app.sh to copy APP_ICON_FILE to ${RESOURCES_DIR}/AppIcon.icns"
        )
        let verifyRange = try #require(
            contents.range(of: verifyStatement),
            "Expected bundle-app.sh to verify ${RESOURCES_DIR}/AppIcon.icns before signing"
        )
        let codesignRange = try #require(
            contents.range(of: codesignCommand),
            "Expected bundle-app.sh to invoke codesign"
        )

        #expect(copyRange.lowerBound < verifyRange.lowerBound)
        #expect(verifyRange.lowerBound < codesignRange.lowerBound)
    }

    @Test("Pre-generated Sources/QuietslipUI/Resources/BrandLogo.png exists and is a 256x256 opaque PNG")
    func pregeneratedBrandLogoPNGExistsAndIs256OpaqueSquare() throws {
        let brandLogoURL = Self.repositoryRoot
            .appendingPathComponent("Sources", isDirectory: true)
            .appendingPathComponent("QuietslipUI", isDirectory: true)
            .appendingPathComponent("Resources", isDirectory: true)
            .appendingPathComponent("BrandLogo.png", isDirectory: false)

        try Self.validateBrandLogoPNG(at: brandLogoURL)
    }

    @Test("generate-app-icon.sh produces BrandLogo.png without mutating default ICNS, and vice versa")
    func generateAppIconScriptProducesBrandLogoWithoutMutatingDefaultICNS() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("jh-brand-logo-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let spacedOutputDir = tempRoot.appendingPathComponent("logo out", isDirectory: true)
        let inputURL = Self.repositoryRoot
            .appendingPathComponent("AppSupport", isDirectory: true)
            .appendingPathComponent("AppIconSource.png", isDirectory: false)
        let defaultICNSURL = Self.repositoryRoot
            .appendingPathComponent("AppSupport", isDirectory: true)
            .appendingPathComponent("AppIcon.icns", isDirectory: false)
        let defaultBrandLogoURL = Self.repositoryRoot
            .appendingPathComponent("Sources", isDirectory: true)
            .appendingPathComponent("QuietslipUI", isDirectory: true)
            .appendingPathComponent("Resources", isDirectory: true)
            .appendingPathComponent("BrandLogo.png", isDirectory: false)

        // 1. --brand-logo-output without --output must generate only the 256x256 PNG and not touch AppSupport/AppIcon.icns
        let icnsBefore = try Self.fileSnapshot(at: defaultICNSURL)
        let logoOnlyURL = spacedOutputDir.appendingPathComponent("BrandLogo.png", isDirectory: false)

        let logoOnlyResult = try Self.runGeneratorScript(arguments: [
            "--input", inputURL.path,
            "--brand-logo-output", logoOnlyURL.path
        ])
        #expect(logoOnlyResult.exitCode == 0, "Generator script failed (\(logoOnlyResult.exitCode)): \(logoOnlyResult.combinedOutput)")
        try Self.validateBrandLogoPNG(at: logoOnlyURL)

        let icnsAfterLogoOnly = try Self.fileSnapshot(at: defaultICNSURL)
        #expect(icnsAfterLogoOnly.data == icnsBefore.data, "AppSupport/AppIcon.icns contents changed during --brand-logo-output only run")
        #expect(icnsAfterLogoOnly.modificationDate == icnsBefore.modificationDate, "AppSupport/AppIcon.icns mtime changed during --brand-logo-output only run")

        // 2. Both --output and --brand-logo-output must generate both artifacts at their specified paths
        let bothICNSURL = spacedOutputDir.appendingPathComponent("AppIcon.icns", isDirectory: false)
        let bothLogoURL = spacedOutputDir.appendingPathComponent("BrandLogoBoth.png", isDirectory: false)

        let bothResult = try Self.runGeneratorScript(arguments: [
            "--input", inputURL.path,
            "--output", bothICNSURL.path,
            "--brand-logo-output", bothLogoURL.path
        ])
        #expect(bothResult.exitCode == 0, "Generator script failed (\(bothResult.exitCode)): \(bothResult.combinedOutput)")
        _ = try Self.validateICNSFile(at: bothICNSURL)
        try Self.validateBrandLogoPNG(at: bothLogoURL)

        // 3. --output without --brand-logo-output must not touch Sources/QuietslipUI/Resources/BrandLogo.png
        let brandLogoBefore = try Self.fileSnapshot(at: defaultBrandLogoURL)
        let icnsOnlyURL = spacedOutputDir.appendingPathComponent("Only.icns", isDirectory: false)

        let icnsOnlyResult = try Self.runGeneratorScript(arguments: [
            "--input", inputURL.path,
            "--output", icnsOnlyURL.path
        ])
        #expect(icnsOnlyResult.exitCode == 0, "Generator script failed (\(icnsOnlyResult.exitCode)): \(icnsOnlyResult.combinedOutput)")
        _ = try Self.validateICNSFile(at: icnsOnlyURL)

        let brandLogoAfterICNSOnly = try Self.fileSnapshot(at: defaultBrandLogoURL)
        #expect(brandLogoAfterICNSOnly.data == brandLogoBefore.data, "Sources/QuietslipUI/Resources/BrandLogo.png contents changed during --output only run")
        #expect(brandLogoAfterICNSOnly.modificationDate == brandLogoBefore.modificationDate, "Sources/QuietslipUI/Resources/BrandLogo.png mtime changed during --output only run")

        // 4. Default run with no output flags generates both default ICNS and BrandLogo.png
        let fakeRepoRoot = tempRoot.appendingPathComponent("default run repo", isDirectory: true)
        let fakeScriptsDir = fakeRepoRoot.appendingPathComponent("scripts", isDirectory: true)
        let fakeAppSupportDir = fakeRepoRoot.appendingPathComponent("AppSupport", isDirectory: true)
        try FileManager.default.createDirectory(at: fakeScriptsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: fakeAppSupportDir, withIntermediateDirectories: true)

        let fakeScriptURL = fakeScriptsDir.appendingPathComponent("generate-app-icon.sh", isDirectory: false)
        let realScriptURL = Self.repositoryRoot
            .appendingPathComponent("scripts", isDirectory: true)
            .appendingPathComponent("generate-app-icon.sh", isDirectory: false)
        try FileManager.default.copyItem(at: realScriptURL, to: fakeScriptURL)
        try FileManager.default.copyItem(
            at: inputURL,
            to: fakeAppSupportDir.appendingPathComponent("AppIconSource.png", isDirectory: false)
        )

        let defaultProcess = Process()
        defaultProcess.executableURL = fakeScriptURL
        defaultProcess.arguments = []
        defaultProcess.currentDirectoryURL = fakeRepoRoot
        let defaultPipe = Pipe()
        defaultProcess.standardOutput = defaultPipe
        defaultProcess.standardError = defaultPipe
        try defaultProcess.run()
        let defaultOutputData = defaultPipe.fileHandleForReading.readDataToEndOfFile()
        defaultProcess.waitUntilExit()
        let defaultOutput = String(data: defaultOutputData, encoding: .utf8) ?? ""

        #expect(defaultProcess.terminationStatus == 0, "Default no-flag run failed (\(defaultProcess.terminationStatus)): \(defaultOutput)")
        _ = try Self.validateICNSFile(at: fakeAppSupportDir.appendingPathComponent("AppIcon.icns", isDirectory: false))
        try Self.validateBrandLogoPNG(
            at: fakeRepoRoot
                .appendingPathComponent("Sources", isDirectory: true)
                .appendingPathComponent("QuietslipUI", isDirectory: true)
                .appendingPathComponent("Resources", isDirectory: true)
                .appendingPathComponent("BrandLogo.png", isDirectory: false)
        )
    }

    @Test("generate-app-icon.sh rejects empty/missing --brand-logo-output and invalid inputs before writing logo")
    func generateAppIconScriptRejectsEmptyBrandLogoOutputFlag() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("jh-brand-logo-invalid-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let emptyValueResult = try Self.runGeneratorScript(arguments: ["--brand-logo-output", ""])
        #expect(emptyValueResult.exitCode != 0, "Expected non-zero exit for empty --brand-logo-output")
        #expect(
            emptyValueResult.combinedOutput.contains("--brand-logo-output requires a non-empty file path"),
            "Expected missing value error for empty --brand-logo-output, got: \(emptyValueResult.combinedOutput)"
        )

        let missingValueResult = try Self.runGeneratorScript(arguments: ["--brand-logo-output"])
        #expect(missingValueResult.exitCode != 0, "Expected non-zero exit for trailing --brand-logo-output")
        #expect(
            missingValueResult.combinedOutput.contains("--brand-logo-output requires a non-empty file path"),
            "Expected missing value error for trailing --brand-logo-output, got: \(missingValueResult.combinedOutput)"
        )

        let undersizedPNG = tempRoot.appendingPathComponent("small-512.png", isDirectory: false)
        try Self.writeSolidPNG(width: 512, height: 512, to: undersizedPNG)

        let nonSquarePNG = tempRoot.appendingPathComponent("nonsquare-1200x1024.png", isDirectory: false)
        try Self.writeSolidPNG(width: 1200, height: 1024, to: nonSquarePNG)

        let missingPNG = tempRoot.appendingPathComponent("does-not-exist.png", isDirectory: false)

        let invalidInputCases: [(name: String, input: URL, output: URL, expectedErrorSubstring: String)] = [
            ("undersized 512x512", undersizedPNG, tempRoot.appendingPathComponent("bad-small.png", isDirectory: false), "at least 1024x1024"),
            ("non-square 1200x1024", nonSquarePNG, tempRoot.appendingPathComponent("bad-nonsquare.png", isDirectory: false), "must be square"),
            ("missing input", missingPNG, tempRoot.appendingPathComponent("bad-missing.png", isDirectory: false), "input image not found")
        ]

        for testCase in invalidInputCases {
            let result = try Self.runGeneratorScript(arguments: [
                "--input", testCase.input.path,
                "--brand-logo-output", testCase.output.path
            ])
            #expect(
                result.exitCode != 0,
                "Expected non-zero exit code for \(testCase.name) with --brand-logo-output, got 0"
            )
            #expect(
                result.combinedOutput.contains(testCase.expectedErrorSubstring),
                "Expected error containing '\(testCase.expectedErrorSubstring)' for \(testCase.name), got: \(result.combinedOutput)"
            )
            #expect(
                !FileManager.default.fileExists(atPath: testCase.output.path),
                "Expected no brand logo file for \(testCase.name) at \(testCase.output.path)"
            )
        }
    }

    @Test("scripts/bundle-app.sh validates bundled BrandLogo.png before signing")
    func bundleScriptValidatesBundledBrandLogoBeforeSigning() throws {
        let scriptURL = Self.repositoryRoot
            .appendingPathComponent("scripts", isDirectory: true)
            .appendingPathComponent("bundle-app.sh", isDirectory: false)
        let contents = try String(contentsOf: scriptURL, encoding: .utf8)

        let verifyPrimary = #"${UI_RESOURCE_BUNDLE}/Contents/Resources/BrandLogo.png"#
        let codesignCommand = "codesign --force --deep --sign"

        let verifyRange = try #require(
            contents.range(of: verifyPrimary),
            "Expected bundle-app.sh to verify BrandLogo.png inside ${UI_RESOURCE_BUNDLE}/Contents/Resources/"
        )
        let codesignRange = try #require(
            contents.range(of: codesignCommand),
            "Expected bundle-app.sh to invoke codesign"
        )

        #expect(verifyRange.lowerBound < codesignRange.lowerBound)
    }
}
