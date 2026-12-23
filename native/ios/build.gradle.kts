// The iOS provider: the shared core in ../core compiled with Kotlin/Native into
// StillwaveCore.xcframework, which ios/StillwaveIOS links (docs/IOS.md).
// Build with the Android wrapper:
//   ./android/gradlew -p native/ios assembleStillwaveCoreReleaseXCFramework
import org.jetbrains.kotlin.gradle.plugin.mpp.apple.XCFramework

plugins {
    kotlin("multiplatform") version "2.5.0"
}

kotlin {
    val xcf = XCFramework("StillwaveCore")
    listOf(iosArm64(), iosSimulatorArm64()).forEach { target ->
        target.binaries.framework {
            baseName = "StillwaveCore"
            isStatic = true
            xcf.add(this)
        }
    }

    sourceSets {
        iosMain {
            // The shared provider logic. SABR (java.io streams) and the Media3
            // DSP are JVM-only for now; see docs/IOS.md.
            kotlin.srcDir("../core/src/main/kotlin")
            kotlin.exclude("**/sabr/**", "**/core/dsp/**")
            kotlin.srcDir("../core/src/ios/kotlin")
            dependencies {
                // Same pinned revision as android/app/build.gradle.kts; keep them in step.
                implementation("com.github.MetrolistGroup.innertubex:innertubex:1956379e0a4518760b667e673e5ab60460314842")
                implementation("io.ktor:ktor-client-darwin:3.6.2")
                implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.11.0")
                implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.13.0")
            }
        }
    }
}

// Copies the release framework where the StillwaveIOS pod links it from.
val installIosCore by tasks.registering(Sync::class) {
    dependsOn("assembleStillwaveCoreReleaseXCFramework")
    from(layout.buildDirectory.dir("XCFrameworks/release/StillwaveCore.xcframework"))
    into(rootDir.resolve("../../ios/StillwaveIOS/Frameworks/StillwaveCore.xcframework"))
}
