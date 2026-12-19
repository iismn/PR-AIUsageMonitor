import Foundation

// Explicitly opt in from the context menu. Keep existing status line commands intact.
struct ClaudeLink {
    enum LinkError: Error {case unavailable}
    let url:URL
    let command:String
    init(home:URL=FileManager.default.homeDirectoryForCurrentUser,binary:URL=Bundle.main.executableURL!) {
        url=home.appendingPathComponent(".claude/settings.json")
        command="'"+binary.path.replacingOccurrences(of:"'",with:"'\\''")+"' --claude-status"
    }
    private func config() throws -> [String:Any] {
        guard FileManager.default.fileExists(atPath:url.path) else {return [:]}
        guard (try url.resourceValues(forKeys:[.isSymbolicLinkKey])).isSymbolicLink != true,
              let value=try JSONSerialization.jsonObject(with:Data(contentsOf:url)) as? [String:Any] else {throw LinkError.unavailable}
        return value
    }
    var installed:Bool {
        guard let data=try? config(),let s=data["statusLine"] as? [String:Any] else{return false}
        return s["command"] as? String == command
    }
    func set(_ enabled:Bool) throws {
        var data=try config()
        if enabled {
            guard data["statusLine"]==nil else {throw LinkError.unavailable}
            data["statusLine"]=["type":"command","command":command]
        } else {
            guard let s=data["statusLine"] as? [String:Any],s["command"] as? String==command else {throw LinkError.unavailable}
            data.removeValue(forKey:"statusLine")
        }
        try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
        try JSONSerialization.data(withJSONObject:data,options:[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]).write(to:url,options:.atomic)
    }
}
