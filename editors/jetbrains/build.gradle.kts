import org.jetbrains.intellij.platform.gradle.TestFrameworkType

plugins {
    id("java")
    id("org.jetbrains.kotlin.jvm") version "2.1.21"
    id("org.jetbrains.intellij.platform") version "2.20.1"
}

group = "io.github.aaryanbindage"
version = providers.gradleProperty("pluginVersion").get()

repositories {
    mavenCentral()
    intellijPlatform { defaultRepositories() }
}

kotlin {
    jvmToolchain(21)
    compilerOptions {
        // the platform bundles its own Kotlin runtime; stay on a language level it ships
        apiVersion.set(org.jetbrains.kotlin.gradle.dsl.KotlinVersion.KOTLIN_2_0)
        languageVersion.set(org.jetbrains.kotlin.gradle.dsl.KotlinVersion.KOTLIN_2_1)
    }
}

dependencies {
    intellijPlatform {
        intellijIdeaCommunity(providers.gradleProperty("platformVersion"))
        plugin("com.redhat.devtools.lsp4ij", providers.gradleProperty("lsp4ijVersion").get())
        testFramework(TestFrameworkType.Platform)
    }
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.opentest4j:opentest4j:1.3.0")
}

intellijPlatform {
    pluginConfiguration {
        version = providers.gradleProperty("pluginVersion")
        ideaVersion {
            sinceBuild = providers.gradleProperty("pluginSinceBuild")
            untilBuild = provider { null }
        }
    }
    pluginVerification {
        ides { recommended() }
    }
}

// The Quill compiler (quill.py, std/, boot/) and the language server ship inside the
// plugin, next to its lib/ folder, so it works without a Quill checkout.
val repoRoot = layout.projectDirectory.dir("../..")
val bundleQuill = tasks.register<Sync>("bundleQuill") {
    into(layout.buildDirectory.dir("quill-bundle"))
    from(repoRoot) {
        include("quill*.py", "LICENSE")
        into("compiler")
    }
    from(repoRoot.dir("std")) { into("compiler/std"); exclude("**/__pycache__/**") }
    from(repoRoot.dir("boot")) { into("compiler/boot"); exclude("compile_flags.txt") }
    from(repoRoot.file("editors/vscode/server/quill_lsp.py")) { into("server") }
}

tasks {
    prepareSandbox {
        dependsOn(bundleQuill)
        from(bundleQuill) { into(intellijPlatform.projectName.map { "$it" }) }
    }
    prepareTestSandbox {
        dependsOn(bundleQuill)
        from(bundleQuill) { into(intellijPlatform.projectName.map { "$it" }) }
    }
}
