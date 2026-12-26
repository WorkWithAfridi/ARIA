// The Windows provider sidecar: the shared core in ../core run as a process
// that Flutter talks to with JSON lines. Build with the Android wrapper:
//   android\gradlew.bat -p native\desktop installDist
plugins {
    kotlin("jvm") version "2.5.0"
    application
}

kotlin {
    compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) }
    sourceSets.main {
        kotlin.srcDir("../core/src/main/kotlin")
        kotlin.srcDir("../core/src/jvm/kotlin")
    }
}

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

dependencies {
    // Same pinned revision as android/app/build.gradle.kts; keep them in step.
    implementation("com.github.MetrolistGroup.innertubex:innertubex-desktop:1956379e0a4518760b667e673e5ab60460314842")
    // NewPipeExtractor (GPL-3.0): the second YouTube engine (docs/PROVIDERS.md P2); keep both builds on one tag.
    implementation("com.github.TeamNewPipe:NewPipeExtractor:v0.27.2")
    implementation("io.ktor:ktor-client-okhttp:3.6.2")
    implementation("com.squareup.okhttp3:okhttp:5.5.1")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.10.2")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.9.0")
    runtimeOnly("org.slf4j:slf4j-nop:2.0.17")
    testImplementation(kotlin("test"))
}

application {
    mainClass.set("com.workwithafridi.aria.desktop.MainKt")
    applicationName = "aria-core"
    applicationDefaultJvmArgs = listOf("-Xmx256m", "-XX:+UseSerialGC", "-XX:TieredStopAtLevel=1")
}

tasks.test { useJUnitPlatform() }
