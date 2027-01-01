rootProject.name = "aria-web-core"

pluginManagement {
    repositories { gradlePluginPortal(); mavenCentral(); google() }
}
dependencyResolutionManagement {
    // The Kotlin/JS plugin adds its own Node and Yarn repositories.
    repositoriesMode.set(RepositoriesMode.PREFER_PROJECT)
    repositories {
        mavenCentral()
        google()
        maven("https://jitpack.io")
    }
}
