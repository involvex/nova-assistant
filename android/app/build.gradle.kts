plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseKeystorePath = System.getenv("ANDROID_KEYSTORE_PATH")
val releaseKeystoreFile =
    releaseKeystorePath?.takeIf { it.isNotBlank() }?.let { file(it) }

android {
    namespace = "dev.nova.assistant"
    compileSdk = 37
    ndkVersion = "28.2.13676358"

    defaultConfig {
        applicationId = "dev.nova.assistant"
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        ndk {
            abiFilters.addAll(listOf("arm64-v8a"))
        }

        multiDexEnabled = true
    }

    flavorDimensions += "distribution"
    productFlavors {
        create("foss") {
            dimension = "distribution"
        }
        create("play") {
            dimension = "distribution"
            isDefault = true
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin")
        }
        getByName("test") {
            java.srcDirs("src/test/kotlin")
        }
    }

    signingConfigs {
        if (releaseKeystoreFile != null && releaseKeystoreFile.exists()) {
            create("release") {
                storeFile = releaseKeystoreFile
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD") ?: ""
                keyAlias = System.getenv("ANDROID_KEY_ALIAS") ?: ""
                keyPassword = System.getenv("ANDROID_KEY_PASSWORD") ?: ""
            }
        }
    }

    buildTypes {
        getByName("debug") {
            isMinifyEnabled = false
        }
        getByName("release") {
            isMinifyEnabled = true
            val releaseConfig = signingConfigs.findByName("release")
            if (releaseConfig != null) {
                signingConfig = releaseConfig
            }
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    packaging {
        resources {
            excludes += listOf(
                "META-INF/LICENSE",
                "META-INF/LICENSE.txt",
                "META-INF/NOTICE",
                "META-INF/NOTICE.txt",
            )
        }
        // Drop unused native stacks that fail Android 17's GNU_RELRO 16 KB
        // end rule. Nova selects only CPU/GPU backends (never NPU / QNN) and
        // diffusion uses the Z-Image LiteRT host loop, not MediaPipe
        // ImageGenerator. libimagegenerator_gpu.so has no upstream rebuild.
        jniLibs {
            excludes += listOf(
                "**/libQnn*.so",
                "**/libLiteRtDispatch_Qualcomm.so",
                "**/libimagegenerator_gpu.so",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("com.google.android.material:material:1.11.0")
    implementation("dev.rikka.shizuku:api:13.1.5")
    implementation("dev.rikka.shizuku:provider:13.1.5")
    implementation("androidx.window:window:1.1.0")
    implementation("androidx.window:window-java:1.1.0")

    // LiteRT replaces org.tensorflow:tensorflow-lite — shipping both causes
    // checkReleaseDuplicateClasses (same org.tensorflow.lite.* in both AARs).
    // Z-Image uses CompiledModel + GPU FP32; FLUX stub still uses Interpreter
    // from this same artifact (package org.tensorflow.lite stays).
    // `litert-api` pulls Play Asset Delivery; keep it on the play flavour only.
    add("playImplementation", "com.google.ai.edge.litert:litert:2.3.0")
    add("playImplementation", "com.google.ai.edge.litert:litert-gpu:2.3.0")
    add("fossImplementation", "com.google.ai.edge.litert:litert:2.3.0")
    add("fossImplementation", "com.google.ai.edge.litert:litert-gpu:2.3.0")

    // JVM unit tests for the Z-Image Turbo host-loop math (no Android runtime).
    testImplementation("junit:junit:4.13.2")
}

configurations.configureEach {
    val configurationName = name
    if (
        configurationName.contains("foss", ignoreCase = true) &&
        configurationName.contains("RuntimeClasspath", ignoreCase = true)
    ) {
        exclude(group = "com.google.android.play")
        exclude(group = "com.google.android.gms")
        exclude(group = "com.google.firebase")
        exclude(group = "com.google.android.datatransport")
    }
    // shared_preferences_android still pulls DataStore 1.1.7, whose
    // libdatastore_shared_counter.so fails the 16 KB RELRO-end rule.
    // 1.2.1 rebuilds that library with a page-aligned RELRO end.
    resolutionStrategy.eachDependency {
        if (requested.group == "androidx.datastore") {
            useVersion("1.2.1")
            because("16 KB GNU_RELRO end alignment for libdatastore_shared_counter.so")
        }
    }
}