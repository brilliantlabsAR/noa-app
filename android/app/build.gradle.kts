import java.io.File
import java.io.FileInputStream
import java.io.RandomAccessFile
import java.util.Properties
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android Gradle plugin.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

val qlipPluginLibs = file("../../../TheStageAI.AndroidSDK/plugin/qlip_sdk/android/libs")

android {
    namespace = "xyz.brilliant.noa"
    // 37, above Flutter's default (36): flutter_local_notifications 23,
    // permission_handler_android 14 and mcumgr_flutter 0.10 compile against 37.
    compileSdk = 37
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    sourceSets {
        getByName("main").java.srcDir("src/main/kotlin")
    }

    // AGP 8+ does not generate BuildConfig unless this is on.
    // NoaLog (and any DEBUG gates) need BuildConfig.DEBUG in release compiles.
    buildFeatures {
        buildConfig = true
    }

    defaultConfig {
        applicationId = "xyz.brilliant.noa"
        minSdk = 28 // qlip_sdk / QNN — above flutter.minSdkVersion (24)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Native (liblc3) config
        externalNativeBuild {
            cmake {
                cppFlags += ""
                abiFilters += listOf("armeabi-v7a", "arm64-v8a")
            }
        }
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }
    }

    // Flavours pick the Firebase project and tester switches (docs/FLAVOURS.md). Same
    // applicationId: one Play listing, one install per phone.
    flavorDimensions += "env"
    productFlavors {
        create("dev") {
            dimension = "env"
            isDefault = true
        }
        create("prod") {
            dimension = "env"
        }
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = (keystoreProperties["storeFile"] as String?)?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {
        getByName("release") {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            manifestPlaceholders["usesCleartextTraffic"] = "false"
        }
        getByName("debug") {
            isMinifyEnabled = false
            isShrinkResources = false
            manifestPlaceholders["usesCleartextTraffic"] = "true"
        }
    }

    packaging {
        jniLibs {
            // TheStage SDK 0.7.1+ opens NPU models whether or not native
            // libraries are extracted. Kept so installs and in-place updates keep
            // extracting them as before; AGP sets extractNativeLibs from this.
            useLegacyPackaging = true
            pickFirsts +=
                listOf(
                    "lib/arm64-v8a/libonnxruntime.so",
                    "lib/arm64-v8a/libonnxruntime4j_jni.so",
                    "lib/arm64-v8a/libc++_shared.so",
                )
        }
    }

    assetPacks +=
        listOf(
            ":thestageai_models_vad",
            ":thestageai_models_wake_word",
            ":thestageai_models_speaker_id",
            ":thestageai_models_whisper",
            ":thestageai_models_smart_turn",
            ":thestageai_models_phonon",
            ":thestageai_models_nemotron_diarization",
            ":thestageai_models_lfm_vl",
            ":thestageai_models_mobile_clip",
            ":thestageai_models_embedding_gemma",
        )

    bundle {
        deviceTargetingConfig = file("device_targeting_config.xml")
        deviceGroup {
            enableSplit = true
            defaultGroup = "other"
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("com.google.android.play:app-update:2.1.0")
    implementation("com.google.android.play:review:2.0.1")
    implementation("com.google.android.play:feature-delivery:2.1.0")
    // Required to compile against AiPackManager.showConfirmationDialog
    // (qlip_sdk ships ai-delivery as runtime-only implementation).
    implementation("com.google.android.play:ai-delivery:0.1.1-alpha01")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")

    // TheStage on-device AI — run TheStageAI.AndroidSDK/scripts/setup.sh first.
    // Since SDK 0.6.0 the NPU runtime is inside TheStageCore.aar (no QNN);
    // ONNX Runtime for the CPU models comes from Maven.
    implementation(files("$qlipPluginLibs/TheStageCore.aar"))
    implementation("com.microsoft.onnxruntime:onnxruntime-android:1.27.0")
    // LiteRT core: runs the SDK's Google Tensor (Pixel 10) NPU bundles (0.7.0+).
    implementation("com.google.ai.edge.litert:litert:2.3.0")
    // LiteRT LM (TheStageCore LiteRtLmPipeline — required for R8 release minify)
    implementation("com.google.ai.edge.litertlm:litertlm-android:0.9.0")
    implementation("com.google.code.gson:gson:2.11.0")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
    // On-phone translation for the Live Translator MiniApp step.
    implementation("com.google.mlkit:translate:17.0.3")
}

// ----------------------------------------------------------------------
// Google Play 16 KB alignment for Hexagon DSP skels
// ----------------------------------------------------------------------
// The NPU skels (TheStageCore libhexrt_skel_v*.so; QNN *Skel.so before SDK
// 0.6.0) are EM_HEXAGON (DSP via FastRPC) with p_align=0x1000. Play requires
// every lib/<abi>/*.so to report p_align>=0x4000.
// Congruent ELFs (p_offset == p_vaddr mod page) can safely bump the header
// field only — no byte move. Idempotent; refuses non-congruent skels.
object SkelPAlign16k {
    private const val ALIGN = 0x4000L

    fun bump(root: File?) {
        if (root == null || !root.exists()) {
            return
        }
        // AGP 9 adds file outputs (e.g. the native-libs blame report) next to
        // the merged-libs directory.
        if (root.isFile) {
            if (isSkel(root)) {
                bumpFile(root)
            }
            return
        }
        root.walkTopDown().filter { it.isFile && isSkel(it) }.forEach { bumpFile(it) }
    }

    private fun isSkel(f: File): Boolean = f.name.lowercase().contains("skel") && f.name.endsWith(".so")

    private fun bumpFile(f: File) {
        RandomAccessFile(f, "rw").use { raf ->
            val ident = readBytes(raf, 0L, 16)
            if (ident[0] != 0x7f.toByte() ||
                ident[1] != 'E'.code.toByte() ||
                ident[2] != 'L'.code.toByte() ||
                ident[3] != 'F'.code.toByte()
            ) {
                return
            }
            val is64 = (ident[4].toInt() and 0xff) == 2
            val le = (ident[5].toInt() and 0xff) == 1
            val phoff: Long
            val phentsize: Int
            val phnum: Int
            val alignField: Int
            val fieldSize: Int
            if (is64) {
                phoff = getU(raf, le, 0x20L, 8)
                phentsize = getU(raf, le, 0x36L, 2).toInt()
                phnum = getU(raf, le, 0x38L, 2).toInt()
                alignField = 48
                fieldSize = 8
            } else {
                phoff = getU(raf, le, 0x1cL, 4)
                phentsize = getU(raf, le, 0x2aL, 2).toInt()
                phnum = getU(raf, le, 0x2cL, 2).toInt()
                alignField = 28
                fieldSize = 4
            }
            var patched = 0
            for (i in 0 until phnum) {
                val base = phoff + i.toLong() * phentsize
                if (getU(raf, le, base, 4) != 1L) {
                    continue // PT_LOAD only
                }
                val pOff = if (is64) getU(raf, le, base + 8L, 8) else getU(raf, le, base + 4L, 4)
                val pVaddr = if (is64) getU(raf, le, base + 16L, 8) else getU(raf, le, base + 8L, 4)
                if ((pOff % ALIGN) != (pVaddr % ALIGN)) {
                    throw GradleException(
                        "${f.name}: LOAD seg $i not 16 KB-congruent " +
                            "(off=$pOff vaddr=$pVaddr) — unsafe bare bump",
                    )
                }
                if (getU(raf, le, base + alignField, fieldSize) < ALIGN) {
                    putU(raf, le, base + alignField, fieldSize, ALIGN)
                    patched++
                }
            }
            if (patched > 0) {
                println("[align16k] ${f.name}: bumped $patched LOAD hdr(s)")
            }
        }
    }

    private fun readBytes(raf: RandomAccessFile, off: Long, n: Int): ByteArray {
        val b = ByteArray(n)
        raf.seek(off)
        raf.readFully(b)
        return b
    }

    private fun getU(raf: RandomAccessFile, le: Boolean, off: Long, n: Int): Long {
        val b = readBytes(raf, off, n)
        var v = 0L
        for (i in 0 until n) {
            val byt = b[i].toLong() and 0xffL
            v = if (le) (v or (byt shl (8 * i))) else ((v shl 8) or byt)
        }
        return v
    }

    private fun putU(raf: RandomAccessFile, le: Boolean, off: Long, n: Int, value: Long) {
        val b = ByteArray(n)
        for (i in 0 until n) {
            val shift = if (le) (8 * i) else (8 * (n - 1 - i))
            b[i] = ((value ushr shift) and 0xffL).toByte()
        }
        raf.seek(off)
        raf.write(b)
    }
}

tasks.configureEach {
    val isMerge = name.startsWith("merge") && name.endsWith("NativeLibs")
    val isStrip = name.startsWith("strip") && name.endsWith("DebugSymbols")
    if (isMerge || isStrip) {
        doLast {
            outputs.files.forEach { out -> SkelPAlign16k.bump(out) }
        }
    }
}
