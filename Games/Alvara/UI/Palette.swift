import SuiteUI
import SwiftUI

/// Uma maquete vista de cima: telhado de barro, laje, toldo e telha de zinco.
enum Palette {
    static let grass = Color(light: 0xD9DDC2, dark: 0x2C332B)
    static let grid = Color(light: 0xCBD0B2, dark: 0x343C33)
    static let outside = Color(light: 0xD3D7DA, dark: 0x131517)
    static let water = Color(light: 0x9CC3D6, dark: 0x243F50)
    static let wave = Color(light: 0xB9D7E4, dark: 0x31536A)
    static let shore = Color(light: 0xEADFC0, dark: 0x4A4534)
    static let tree = Color(light: 0x6F9A62, dark: 0x3F6240)
    static let treeLight = Color(light: 0x8DB57C, dark: 0x54794F)
    static let road = Color(light: 0x8C9097, dark: 0x4A4F56)
    static let roadMark = Color(light: 0xE8E9EB, dark: 0x9BA1A9)
    static let sidewalk = Color(light: 0xC9CBCD, dark: 0x5E646C)
    static let bridge = Color(light: 0xB79A74, dark: 0x6E5B42)
    static let lot = Color(light: 0xEFE9DA, dark: 0x3A3D3C)
    static let lotEdge = Color(light: 0xB9AF96, dark: 0x656963)
    static let yard = Color(light: 0xC5D1A5, dark: 0x3B4738)
    static let paved = Color(light: 0xD8D5CC, dark: 0x43474B)
    static let shadow = Color.black.opacity(0.22)
    static let clay = Color(light: 0xC8704A, dark: 0xA85A3A)
    static let clayDark = Color(light: 0xA85636, dark: 0x8A472C)
    static let slab = Color(light: 0xF4EEE2, dark: 0xB9B2A4)
    static let slabEdge = Color(light: 0xB8AC98, dark: 0x7F796D)
    static let plum = Color(light: 0x8A4F7D, dark: 0x9B6090)
    static let plumLight = Color(light: 0xE9D3E4, dark: 0xC9A9C2)
    static let zinc = Color(light: 0x8FA0AB, dark: 0x6D7D88)
    static let zincDark = Color(light: 0x6C7D89, dark: 0x53626D)
    static let ochre = Color(light: 0xD9A441, dark: 0xB58735)
    static let civic = Color(light: 0xFBFAF5, dark: 0x454B52)
    static let civicEdge = Color(light: 0x4B6E8C, dark: 0x8FB2CF)
    static let civicInk = Color(light: 0x2F4C66, dark: 0xD9E6F0)
    static let warning = hex(0xC23B2C)

    static func hex(_ value: UInt32) -> Color {
        Color(.sRGB, red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }
}
