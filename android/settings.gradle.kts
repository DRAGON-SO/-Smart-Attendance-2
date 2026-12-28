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
        maven { url = uri("https://maven-central.storage-download.googleapis.com/maven2/") }
        gradlePluginPortal()
        mavenCentral()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.3.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
}

include(":app")

// Binary assets are stored in the repo as .b64 text and decoded by CI
// before building. Remove the leftover .b64 files so resource packaging
// does not reject them (res files must end in .xml or .png).
listOf(file("app/src/main/res"), file("../assets")).forEach { dir ->
    if (dir.exists()) {
        dir.walkTopDown()
            .filter { it.isFile && (it.name.endsWith(".b64") || it.name.contains(".b64.part-")) }
            .forEach { it.delete() }
    }
}
