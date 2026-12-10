// pdfx declares standalone build tools for projects that embed it without
// Flutter. Keep this subproject on the same AGP and Kotlin classpath as the app.
subprojects {
    if (name == "pdfx") {
        buildscript.configurations.configureEach {
            resolutionStrategy.eachDependency {
                when {
                    requested.group == "com.android.tools.build" && requested.name == "gradle" -> useVersion("9.0.1")
                    requested.group == "org.jetbrains.kotlin" && requested.name == "kotlin-gradle-plugin" -> useVersion("2.3.20")
                }
            }
        }
    }
}
allprojects {
    repositories {
        google()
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

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
