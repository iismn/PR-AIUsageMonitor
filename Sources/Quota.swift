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
    // `claude -p /usage` is a local command: no model call, no tokens. Its reply is
    // text such as "Current session: 18% used · resets Dec 23 at 1:30pm (Asia/Seoul)".
    static func fromClaude(_ data:Data,at now:Date=Date())->[Quota] {
        guard let reply=try? JSONSerialization.jsonObject(with:data) as? [String:Any],reply["is_error"] as? Bool != true,
              let text=reply["result"] as? String,
              let line=try? NSRegularExpression(pattern:#"^Current (session|week \(all models\)): ([0-9]{1,3})% used · resets (.{2,40}) \(([A-Za-z0-9_+/-]+)\)$"#,options:.anchorsMatchLines) else{return []}
        var out=[Quota]()
        for match in line.matches(in:text,range:NSRange(text.startIndex...,in:text)) {
            let part=(1...4).map {Range(match.range(at:$0),in:text).map {String(text[$0])} ?? ""}
            let hours=part[0]=="session" ? 5:168
            guard !out.contains(where:{$0.hours==hours}),let used=Double(part[1]),(0...100).contains(used),
                  let zone=TimeZone(identifier:part[3]),let reset=resetDate(part[2],zone:zone,now:now),
                  reset>now,reset<now.addingTimeInterval(8*86400) else {continue}
            out.append(Quota(group:1,hours:hours,left:100-used,reset:reset.timeIntervalSince1970,seen:now.timeIntervalSince1970))
        }
        return out
    }
    private static func resetDate(_ text:String,zone:TimeZone,now:Date)->Date? {
        let value=text.replacingOccurrences(of:" at ",with:", ")
        let reader=DateFormatter()
        reader.locale=Locale(identifier:"en_US_POSIX")
        reader.timeZone=zone
        reader.isLenient=false
        reader.amSymbol="am";reader.pmSymbol="pm"
        // The CLI omits the current year and zero minutes, and older versions omit today's date.
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=zone
        reader.defaultDate=calendar.startOfDay(for:now)
        for day in ["MMM d, yyyy, ","MMM d, ",""] {
            for time in ["h:mma","ha"] {
                reader.dateFormat=day+time
                guard let date=reader.date(from:value) else {continue}
                return day.isEmpty && date<=now ? date.addingTimeInterval(86400):date
            }
        }
        return nil
    }
    static func fetchClaude(home:URL=FileManager.default.homeDirectoryForCurrentUser)->[Quota] {
        // Skip hooks, plugins and MCP servers, and leave no session behind.
        // The CLI uses its own sign-in. TokenDot never reads the credentials.
        let folder=claudeURL(home:home).deletingLastPathComponent()
        try? FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        guard let data=output(of:["/.local/bin/claude","/.claude/local/claude"].map {home.path+$0}+["/opt/homebrew/bin/claude","/usr/local/bin/claude"],
                              ["-p","/usage","--output-format","json","--no-session-persistence","--safe-mode","--strict-mcp-config","--tools",""],in:folder) else{return []}
        return fromClaude(data)
    }
    static func fetchAGY()->[Quota] {
        let home=FileManager.default.homeDirectoryForCurrentUser
        guard let data=output(of:["/.gemini/bin/agy","/.local/bin/agy"].map {home.path+$0}+["/opt/homebrew/bin/agy","/usr/local/bin/agy"],
                              ["usage","--json"],in:home) else{return []}
        return fromAGY(data)
    }
    private static func output(of paths:[String],_ arguments:[String],in folder:URL)->Data? {
        guard let path=paths.first(where:FileManager.default.isExecutableFile(atPath:)) else{return nil}
        let task=Process(), pipe=Pipe()
        task.executableURL=URL(fileURLWithPath:path)
        task.currentDirectoryURL=folder
        task.arguments=arguments
        task.standardInput=FileHandle.nullDevice
        task.standardOutput=pipe
        task.standardError=FileHandle.nullDevice
        let done=DispatchSemaphore(value:0)
        task.terminationHandler={_ in done.signal()}
        do{try task.run()}catch{return nil}
        guard done.wait(timeout:.now()+18) == .success else {task.terminate();return nil}
        guard task.terminationStatus==0 else{return nil}
        return try? pipe.fileHandleForReading.read(upToCount:65536)
    }
    // Claude Code limits from /usage or the optional status line. Persist only the two public counters.
    static func claudeURL(home:URL) -> URL {
        home.appendingPathComponent("Library/Application Support/TokenDot/claude-usage.json")
    }
    static func storeClaude(_ values:[Quota],home:URL=FileManager.default.homeDirectoryForCurrentUser) throws {
        let path=claudeURL(home:home)
        try FileManager.default.createDirectory(at:path.deletingLastPathComponent(),withIntermediateDirectories:true)
        try JSONEncoder().encode(values).write(to:path,options:.atomic)
    }
    static func saveClaude(_ data:Data,home:URL) throws -> String {
        guard let root=try JSONSerialization.jsonObject(with:data) as? [String:Any],
              let windows=root["rate_limits"] as? [String:Any] else{return ""}
        let values=parseLimits(windows,source:1,at:Date())
        guard !values.isEmpty else{return ""}
        try storeClaude(values,home:home)
        return values.map {"\($0.hours == 5 ? "5h":"7d") \(Int($0.left.rounded()))%"}.joined(separator:" · ")
    }
}
