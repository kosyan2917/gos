//
//  gosApp.swift
//  gos
//
//  Created by Никита Косянков on 16.01.2026.
//

import SwiftUI
import SwiftData

@main
struct gosApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: ConversionRecord.self)
    }
}
