# flutter_pdf_text (vendored)

Vendored copy of [flutter_pdf_text 0.9.0](https://github.com/FaFre/flutter-pdf-text)
(MIT, copyright Alessio Luciani). The hosted 0.9.0 Android module still uses
legacy Groovy `compileSdkVersion`, a private AGP 8.6.1 / Kotlin 1.9.22
buildscript, and `apply plugin: 'kotlin-android'`, which AGP 9 rejects.

Dart sources, `PdfTextPlugin.kt`, and the iOS plugin are unchanged. The Android
Gradle build was rewritten to AGP 9 library DSL (`namespace`,
`compileSdk = flutter.compileSdkVersion`) and built-in Kotlin. The optional
JP2ForAndroid decoder is not bundled: its `libopenjpeg.so` is not 16 KB
ELF-aligned, and Nova only extracts PDF text.

Do not switch this dependency back to hosted `flutter_pdf_text: ^0.9.0` without
confirming the new release builds under the repo's AGP / Gradle floors.
