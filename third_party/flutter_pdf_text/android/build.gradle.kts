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
    // JPEG2000/JPX decode (JP2ForAndroid / libopenjpeg.so) is omitted: the
    // published native library is 4 KB ELF-aligned and fails Android 16 KB
    // page-size checks. Nova only extracts PDF text, which does not need JPX.
}
