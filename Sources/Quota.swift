import Foundation

struct Quota: Codable {
    let group:Int // 0 Codex, 1 Claude Code, 2 Gemini, 3 Claude/GPT in Antigravity
    let hours:Int
    let left:Double
    let reset:Double
    let seen:Double

    static func parseLimits(_ limits:[String:Any],source:Int,at date:Date)->[Quota] {
        var items=[Quota]()
        for k in source == 0 ? ["primary","secondary"]:["five_hour","seven_day"] {
            guard let body=limits[k] as? [String:Any],
                  let end=(body["resets_at"] as? NSNumber)?.doubleValue,
                  let used=(body[source==0 ? "used_percent":"used_percentage"] as? NSNumber)?.doubleValue,
                  (0...100).contains(used),end>date.timeIntervalSince1970 else {continue}
            let mins=source == 0 ? (body["window_minutes"] as? NSNumber)?.intValue : (k=="five_hour" ? 300 : 10080)
            guard let mins,mins==300 || mins==10080 else {continue}
            items.append(Quota(group:source,hours:mins/60,left:100-used,reset:end,seen:date.timeIntervalSince1970))
        }
        return items
    }
    static func latest(_ entries:[Quota],now:Date)->[Quota] {
        var lookup=[Int:Quota]()
        for e in entries where e.reset>now.timeIntervalSince1970 {
            let k=e.group*1000+e.hours
            if (lookup[k]?.seen ?? 0)<e.seen {lookup[k]=e}
        }
        return lookup.values.sorted {($0.group,$0.hours)<($1.group,$1.hours)}
    }
    static func fromAGY(_ data:Data,at now:Date=Date())->[Quota] {
        typealias D=[String:Any]
        guard let reply=try? JSONSerialization.jsonObject(with:data) as? D,
              let command=reply["command"] as? D,let result=command["data"] as? D,let groups=result["groups"] as? [D] else{return []}
        let stamp=ISO8601DateFormatter(),millis=ISO8601DateFormatter()
        millis.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        var out=[Quota]()
        for group in groups {
            guard let name=(group["name"] as? String)?.lowercased(),let buckets=group["buckets"] as? [D] else {continue}
            let provider:Int
            if name.contains("gemini"){provider=2}
            else if name.contains("claude") || name.contains("gpt"){provider=3}
            else {continue}
            for bucket in buckets {
                let id=(bucket["id"] as? String ?? "").lowercased()
                let kind=(bucket["window"] as? String ?? "").lowercased()
                let hours:Int
                if kind.contains("week") || id.hasSuffix("-weekly"){hours=168}
                else if kind.contains("five") || kind=="5h" || id.hasSuffix("-5h"){hours=5}
                else {continue}
                guard let left=(bucket["remaining_fraction"] as? NSNumber)?.doubleValue, (0...1).contains(left),
                      let s=bucket["reset_time"] as? String,let reset=stamp.date(from:s) ?? millis.date(from:s), reset>now else {continue}
                out.append(Quota(group:provider,hours:hours,left:left*100,reset:reset.timeIntervalSince1970,seen:now.timeIntervalSince1970))
            }
        }
        return out
    }
    static func fetchAGY()->[Quota] {
        let home=FileManager.default.homeDirectoryForCurrentUser.path
        let paths=[home+"/.gemini/bin/agy",home+"/.local/bin/agy","/opt/homebrew/bin/agy","/usr/local/bin/agy"]
        guard let path=paths.first(where:FileManager.default.isExecutableFile(atPath:)) else{return []}
        let task=Process(), pipe=Pipe()
        task.executableURL=URL(fileURLWithPath:path)
        task.currentDirectoryURL=FileManager.default.homeDirectoryForCurrentUser
        task.arguments=["usage","--json"]
        task.standardInput=FileHandle.nullDevice
        task.standardOutput=pipe
        task.standardError=FileHandle.nullDevice
        let done=DispatchSemaphore(value:0)
        task.terminationHandler={_ in done.signal()}
        do{try task.run()}catch{return []}
        guard done.wait(timeout:.now()+18) == .success else {task.terminate();return []}
        guard task.terminationStatus==0,let data=try? pipe.fileHandleForReading.read(upToCount:65536) else{return []}
        return fromAGY(data)
    }
    // Optional Claude Code status line input. Persist only the two public counters.
    static func claudeURL(home:URL) -> URL {
        home.appendingPathComponent("Library/Application Support/TokenDot/claude-usage.json")
    }
    static func saveClaude(_ data:Data,home:URL) throws -> String {
        guard let root=try JSONSerialization.jsonObject(with:data) as? [String:Any],
              let windows=root["rate_limits"] as? [String:Any] else{return ""}
        let values=parseLimits(windows,source:1,at:Date())
        guard !values.isEmpty else{return ""}
        let path=claudeURL(home:home)
        try FileManager.default.createDirectory(at:path.deletingLastPathComponent(),withIntermediateDirectories:true)
        try JSONEncoder().encode(values).write(to:path,options:.atomic)
        return values.map {"\($0.hours == 5 ? "5h":"7d") \(Int($0.left.rounded()))%"}.joined(separator:" · ")
    }
}
