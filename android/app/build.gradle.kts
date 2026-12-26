import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

dependencies {
    // Audio-only FFmpeg build includes LAME for real MP3 conversion.
    implementation("dev.ffmpegkit-maintained:ffmpeg-kit-audio:8.1.9")
    // InnerTubeX (GPL-3.0) powers search, browse and stream resolution; pinned to a known-good revision.
    implementation("com.github.MetrolistGroup.innertubex:innertubex:1956379e0a4518760b667e673e5ab60460314842")
    // NewPipeExtractor (GPL-3.0): the second YouTube engine (docs/PROVIDERS.md P2); keep both builds on one tag.
    implementation("com.github.TeamNewPipe:NewPipeExtractor:v0.27.2")
    implementation("io.ktor:ktor-client-okhttp:3.6.2")
    implementation("com.squareup.okhttp3:okhttp:5.5.1")
    implementation("androidx.media3:media3-exoplayer:1.12.0-rc01")
    implementation("androidx.media3:media3-session:1.12.0-rc01")
}

// Signing files live outside the repo (see docs/RELEASE.md): $ARIA_SIGNING_DIR,
// else ~/Desktop/aria-signing.
val signingDir = File(
    System.getenv("ARIA_SIGNING_DIR")
        ?: "${System.getProperty("user.home")}/Desktop/aria-signing"
)
val keyProperties = Properties().apply {
    val file = File(signingDir, "key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

android {
    namespace = "com.workwithafridi.aria"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    // Provider logic shared with the Windows sidecar (see docs/WINDOWS.md). It
    // must not use android.* or io.flutter.*.
    sourceSets {
        getByName("main") {
            java.directories.add("../../native/core/src/main/kotlin")
            java.directories.add("../../native/core/src/jvm/kotlin")
        }
    }

    defaultConfig {
        applicationId = "com.workwithafridi.aria"
        testInstrumentationRunner = "com.workwithafridi.aria.Mp3Instrumentation"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (keyProperties.isNotEmpty()) {
                storeFile = File(signingDir, keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Production key from the signing folder outside the repo (see docs/RELEASE.md).
            // Without it (e.g. open-source contributors) fall back to debug signing.
            signingConfig = if (keyProperties.isNotEmpty()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            // Keep rules for NewPipeExtractor and Rhino (see the file).
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

// The TV APK (docs/TV.md D2): `flutter build apk --dart-define=ARIA_BUILD=tv
// --android-project-arg=aria.tv=true`. No product flavors, so every other
// build command stays as it is; the property only adds the TV manifest overlay.
val tvBuild = providers.gradleProperty("aria.tv").orNull == "true"
androidComponents {
    onVariants { variant ->
        if (tvBuild) variant.sources.manifests.addStaticManifestFile("src/tv/AndroidManifest.xml")
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
