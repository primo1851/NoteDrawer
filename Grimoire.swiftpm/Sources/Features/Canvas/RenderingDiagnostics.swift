import os

enum RenderingDiagnostics {
    static let signposter = OSSignposter(subsystem: "com.grimoire.production", category: "Canvas")
}
