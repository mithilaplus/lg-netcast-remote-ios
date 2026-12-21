import Foundation

enum ROAPKey: Int, CaseIterable {
    case power = 1
    case num0 = 2, num1 = 3, num2 = 4, num3 = 5, num4 = 6
    case num5 = 7, num6 = 8, num7 = 9, num8 = 10, num9 = 11
    case up = 12, down = 13, left = 14, right = 15
    case ok = 20, home = 21, menu = 22, back = 23
    case volUp = 24, volDown = 25, mute = 26, chUp = 27, chDown = 28
    case blue = 29, green = 30, red = 31, yellow = 32
    case play = 33, pause = 34, stop = 35, ff = 36, rew = 37
    case skipFF = 38, skipRew = 39, rec = 40
    case epg = 44, info = 45, aspect = 46, input = 47, pip = 48, subtitle = 49
    case mode3D = 400, dash = 402, prevCh = 403, fav = 404, qMenu = 405
    case energy = 409, avMode = 410, simplink = 411, exit = 412, audio = 414, myApps = 417
}

struct TVAppItem: Identifiable, Hashable {
    let auid: String
    let name: String
    var id: String { auid }
}

struct TVChannelItem: Identifiable, Hashable {
    let major: String
    let minor: String
    let sourceIndex: String
    let physicalNum: String
    let chname: String
    var id: String { "\(sourceIndex)-\(major)-\(minor)-\(physicalNum)-\(chname)" }
}

struct TVVolumeInfo {
    let level: String
    let muted: Bool
}

struct DiscoveredTV: Identifiable {
    let ip: String
    let name: String
    var id: String { ip }
}
