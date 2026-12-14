import java.util.Properties

pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    // AGP 8.10+ required for Play AI pack device targeting
    id("com.android.application") version "9.3.3" apply false
    id("com.google.gms.google-services") version "4.6.0" apply false
    id("com.google.firebase.crashlytics") version "3.0.8" apply false
    // Applied by no module. Built-in Kotlin uses this newer compiler from the
    // classpath, which can read the Kotlin 2.4 metadata in mcumgr-ble 3.4.1.
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
    // mcumgr_flutter 0.10 applies the Wire plugin without a version.
    id("com.squareup.wire") version "7.1.0" apply false
}

include(":app")

// Play AI pack modules — prefer android/ai_packs (symlinks), else play.assets.dir
val localProperties =
    Properties().apply {
        val localPropertiesFile = file("local.properties")
        if (localPropertiesFile.exists()) {
            localPropertiesFile.inputStream().use { load(it) }
        }
    }
val playAssetsDir: File =
    localProperties.getProperty("play.assets.dir")?.let { file(it) } ?: file("ai_packs")

val playAiPackModules =
    listOf(
        "thestageai_models_vad",
        "thestageai_models_wake_word",
        "thestageai_models_speaker_id",
        "thestageai_models_whisper",
        "thestageai_models_smart_turn",
        "thestageai_models_phonon",
        "thestageai_models_nemotron_diarization",
        "thestageai_models_lfm_vl",
        "thestageai_models_mobile_clip",
        "thestageai_models_embedding_gemma",
    )

playAiPackModules.forEach { name ->
    val moduleDir = File(playAssetsDir, name)
    if (!moduleDir.exists()) {
        throw GradleException(
            "Play AI pack missing: $moduleDir. " +
                "See android/ai_packs/README.md or set play.assets.dir in local.properties.",
        )
    }
    include(":$name")
    project(":$name").projectDir = moduleDir
}
