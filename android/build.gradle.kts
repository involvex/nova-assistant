allprojects {
    repositories {
        google()
        mavenCentral()
        // flutter_pdf_text runtime JP2 decoder (com.github.Tgo1014:JP2ForAndroid).
        maven { url = uri("https://jitpack.io") }
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

// Redirect every subproject build directory in its own pass. A later
// evaluationDependsOn(":app") can configure :app before :app's own
// subprojects iteration; AGP 9 then bakes getDefaultProguardFile() to
// android/app/build while the default rules are written under build/app.
subprojects {
    if (project == rootProject) return@subprojects

    val projectPath = project.projectDir.absolutePath
    val skipRedirect = projectPath.contains(".pub-cache") ||
                       projectPath.contains("Pub\\Cache") ||
                       projectPath.contains("Pub/Cache") ||
                       projectPath.contains("Pub") ||
                       projectPath.contains(".dart_tool")

    if (!skipRedirect) {
        val newSubprojectBuildDir = newBuildDir.dir(project.name)
        project.layout.buildDirectory.value(newSubprojectBuildDir)
    }
}

subprojects {
    if (project == rootProject) return@subprojects

    pluginManager.withPlugin("com.android.library") {
        extensions.configure<com.android.build.gradle.LibraryExtension> {
            if (productFlavors.isEmpty()) {
                flavorDimensions.add("distribution")
                productFlavors {
                    create("foss") {
                        dimension = "distribution"
                    }
                    create("play") {
                        dimension = "distribution"
                        isDefault = true
                    }
                }
            }
        }

        if (name == "flutter_edge_ai_mediapipe") {
            afterEvaluate {
                val implementation =
                    configurations.findByName("implementation") ?: return@afterEvaluate
                val visionGenerator = implementation.dependencies
                    .filterIsInstance<org.gradle.api.artifacts.ExternalModuleDependency>()
                    .firstOrNull { dep ->
                        dep.group == "com.google.mediapipe" &&
                            dep.name == "tasks-vision-image-generator"
                    }
                if (visionGenerator != null) {
                    implementation.dependencies.remove(visionGenerator)
                    dependencies.add(
                        "playImplementation",
                        "${visionGenerator.group}:${visionGenerator.name}:${visionGenerator.version}",
                    )
                }
            }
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
        }
    }

    // Ensure :app is configured before plugin subprojects so that the FlutterPlugin
    // creates the "flutter" extension on each plugin project before its build.gradle.kts
    // tries to access it (e.g. android_file_picker reads flutter.compileSdkVersion).
    if (project.name != "app") {
        evaluationDependsOn(":app")
    }

    tasks.withType<org.gradle.api.tasks.compile.JavaCompile>().configureEach {
        options.compilerArgs.add("-Xlint:-options")
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
