allprojects {
    repositories {
        google()
        maven { url = uri("https://maven-central.storage-download.googleapis.com/maven2/") }
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

// Align tflite_flutter 0.12.1 Java/Kotlin JVM target to 11 on JDK 21
subprojects {
    tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
        if (project.name == "tflite_flutter") {
            compilerOptions {
                jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11)
            }
        }
    }
    tasks.withType<JavaCompile>().configureEach {
        if (project.name == "tflite_flutter") {
            sourceCompatibility = "11"
            targetCompatibility = "11"
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// Surface the root build failure as a GitHub Actions annotation for diagnosis.
gradle.buildFinished {
    val failure = this.failure
    if (failure != null) {
        var cause: Throwable? = failure
        var depth = 0
        while (cause != null && depth < 6) {
            val msg = (cause.message ?: cause.toString()).replace("\n", " | ").take(900)
            println("::error::BUILD_FAILURE[$depth] ${cause.javaClass.simpleName}: $msg")
            cause = cause.cause
            depth++
        }
    }
}

// Lint in this toolchain crashes on the CI JDK (NoSuchMethodError:
// List.removeLast in CommentDetector). Skip vital lint for release builds.
subprojects {
    tasks.configureEach {
        if (name.startsWith("lintVital")) {
            enabled = false
        }
    }
}
