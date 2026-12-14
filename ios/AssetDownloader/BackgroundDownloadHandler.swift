//
//  BackgroundDownloadHandler.swift
//  AssetDownloader
//

import BackgroundAssets
import ExtensionFoundation
import StoreKit

@main
struct DownloaderExtension: StoreDownloaderExtension {
    // Packs the app passes as `apple_asset` below iOS 27 (IosAppleAssets in
    // Dart). Manifest policies decide which are fetched at install; on-demand
    // ones still download only when a model start asks for them.
    private static let packs: Set<String> = [
        "silero-vad", "wake-word", "speaker-id", "smart-turn", "whisper",
        "phonon", "nemotron-diarization", "lfm-vl",
        "mobile-clip-image", "embedding-gemma",
    ]

    func shouldDownload(_ assetPack: AssetPack) -> Bool {
        // iOS 27+ uses Hugging Face only, so skip every pack there.
        let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        guard major < 27 else {
            return false
        }
        return Self.packs.contains(assetPack.id)
    }
}
