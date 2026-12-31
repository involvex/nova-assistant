group = "me.movenext.flutter_pdf_text"
version = "1.0-SNAPSHOT"

plugins {
    id("com.android.library")
}

// Built-in Kotlin is enabled for this project (android.builtInKotlin=true).
// Do not apply org.jetbrains.kotlin.android; AGP 9 compiles Kotlin itself.

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

android {
    namespace = "me.movenext.flutter_pdf_text"
    compileSdk = flutter.compileSdkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin")
        }
    }

    defaultConfig {
        minSdk = flutter.minSdkVersion
    }
}

dependencies {
    implementation("com.tom-roush:pdfbox-android:2.0.27.0")
    // JP2 image decoding; resolved from JitPack (see root android/build.gradle.kts).
    runtimeOnly("com.github.Tgo1014:JP2ForAndroid:1.0.4")
}
