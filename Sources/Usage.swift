import Foundation

// One aggregate per local calendar day, source and model. No prompt, session
// identifier, or filesystem path is passed to the view or written to disk.
struct Count: Codable, Equatable {
    var input = 0
    var cached = 0
    var output = 0
    var total: Int { input + cached + output }
    static func + (a: Self, b: Self) -> Self {
        Count(input: a.input+b.input, cached: a.cached+b.cached, output: a.output+b.output)
    }
    static func - (a: Self, b: Self) -> Self {
        Count(input: max(0,a.input-b.input), cached: max(0,a.cached-b.cached), output: max(0,a.output-b.output))
    }
}
struct Bucket: Hashable {
    let day: Date
    let source: Int
    let model: String
}
struct Reading: Encodable {
    let age: Int
    let source: Int
    let model: String
    let input, cached, output: Int
}
struct Feed: Encodable {
    let rows: [Reading]
    let failed: Int
    let time: String
    let quotas:[Quota]
}
private struct FileTotals {
    var totals = [Bucket: Count]()
    var last = Count()
    var model = "Codex"
    var complete = false
    var boundary = 0
    var limits = [Quota]()
    // Claude streams may update the same message in place.
    var replies = [String: (Bucket,Count)]()
    mutating func add(_ key: Bucket, _ usage: Count) {
        if usage.total > 0 { totals[key] = (totals[key] ?? Count()) + usage }
    }
}
private struct Stamp: Equatable {
    var date: Date
    var size: Int
    var inode:UInt64 = 0
    var wal:Date? = nil
    var walSize=0
}
private struct Cached {
    var stamp: Stamp
    var data: FileTotals
}
// Accessed only by the serial usage queue.
final class UsageReader: @unchecked Sendable {
    private let fm = FileManager.default
    private var cache = [URL: Cached]()
    private let date: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
        return f
    }()
    private let seconds = ISO8601DateFormatter()
    private let dates: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier:"en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    private var calendar = Calendar.current
    private var cutoff = Date.distantPast
    private var today = Date.distantPast
    private let home: URL
    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {self.home = home}
    private func number(_ value: Any?) -> Int {
        min(1_000_000_000_000,max(0,(value as? NSNumber)?.intValue ?? 0))
    }
    private func label(_ value: Any?, fallback: String) -> String {
        guard let name = value as? String, name.range(of: #"^[\p{L}\p{N}_.: /-]{1,52}$"#, options: .regularExpression) != nil else { return fallback }
        return name
    }
    private func day(_ value: Any?) -> Date? {
        guard let s = value as? String, s.count < 48 else {return nil}
        let stamp = s.count == 10 ? dates.date(from:s) : date.date(from:s) ?? seconds.date(from:s)
        return stamp.map { calendar.startOfDay(for:$0) }
    }
    private typealias Dict = [String:Any]

    private func read(_ url: URL, source: Int, stamp: Stamp) throws -> FileTotals {
        var result = FileTotals()
        if source == 2 {
            for item in try Antigravity.events(url:url) {
                let when=calendar.startOfDay(for:item.date)
                guard when>=cutoff,when<=today else{continue}
                let key=Bucket(day:when,source:2,model:label(item.model,fallback:"Antigravity"))
                if let id=item.response {result.replies["agy|"+id]=(key,item.count)}
                else {result.add(key,item.count)}
            }
            return result
        }
        let handle = try FileHandle(forReadingFrom:url)
        defer {try? handle.close()}
        // For append-only sessions, check the file identity and the end of the
        // last complete record. Re-scan rotated, rewritten or truncated files.
        if let old=cache[url], old.data.complete, old.stamp.inode == stamp.inode,
           stamp.size>old.stamp.size,old.stamp.size>0 {
            let n=min(160,old.stamp.size)
            try handle.seek(toOffset:UInt64(old.stamp.size-n))
            if let bytes=try handle.read(upToCount:n),bytes.count==n,bytes.hashValue==old.data.boundary {
                result=old.data
            }else{try handle.seek(toOffset:0)}
        }
        var previous = result.last
        var current = result.model
        var skip = false
        var buffer = Data()
        func process(_ bytes: Data) {
            if bytes.isEmpty {return}
            do {
                let head = String(decoding:bytes.prefix(256),as:UTF8.self)
                if source == 0 && !head.contains("\"token_count\"") && !head.contains("\"turn_context\"") { return }
                if source == 1 && !head.contains("rate_limit_event") && (bytes.range(of:Data("\"usage\"".utf8)) == nil || bytes.range(of:Data("\"assistant\"".utf8)) == nil) { return }
            }
            guard let item = try? JSONSerialization.jsonObject(with:bytes) as? Dict else {return}
            if source == 0 {
                guard let body = item["payload"] as? Dict else {return}
                if item["type"] as? String == "turn_context" {
                    current = label(body["model"],fallback:"Codex")
                    return
                }
                if body["type"] as? String == "token_count",let limits=body["rate_limits"] as? Dict,
                   (limits["limit_id"] as? String ?? "codex")=="codex",
                   let stamp=item["timestamp"] as? String,let when=date.date(from:stamp) ?? seconds.date(from:stamp),when>=cutoff {
                    result.limits.append(contentsOf:Quota.parseLimits(limits,source:0,at:when))
                }
                guard item["type"] as? String == "event_msg", body["type"] as? String == "token_count",
                      let info = body["info"] as? Dict, let use = info["total_token_usage"] as? Dict else {return}
                let base = number(use["input_tokens"])
                let hit = min(base,number(use["cached_input_tokens"]))
                // Cached tokens are already in input. Reasoning is included in output.
                let value = Count(input:base-hit,cached:hit,output:number(use["output_tokens"]))
                let delta = value.total < previous.total ? value : value-previous
                previous = value
                guard let when = day(item["timestamp"]), when >= cutoff, when <= today else { return }
                result.add(Bucket(day:when,source:0,model:current),delta)
            } else if source == 1 {
                if let hint=item["rate_limit_info"] as? Dict,let share=(hint["utilization"] as? NSNumber)?.doubleValue,
                   (0...1).contains(share),let end=(hint["resetsAt"] as? NSNumber)?.doubleValue,
                   let kind=hint["rateLimitType"] as? String,["five_hour","seven_day"].contains(kind),
                   let stamp=(item["timestamp"] ?? item["_audit_timestamp"]) as? String,
                   let observed=date.date(from:stamp) ?? seconds.date(from:stamp) {
                    result.limits.append(Quota(group:1,hours:kind=="five_hour" ? 5:168,left:(1-share)*100,reset:end,seen:observed.timeIntervalSince1970))
                }
                guard item["type"] as? String == "assistant", let message = item["message"] as? Dict,
                      let u = message["usage"] as? Dict, let when = day(item["timestamp"]), when >= cutoff, when <= today else { return }
                let key = Bucket(day:when,source:1,model:label(message["model"],fallback:"Claude Code"))
                let c = Count(input:number(u["input_tokens"])+number(u["cache_creation_input_tokens"]),
                              cached:number(u["cache_read_input_tokens"]),output:number(u["output_tokens"]))
                if let id = message["id"] as? String, !id.isEmpty {
                    let k = id+"|"+(item["requestId"] as? String ?? "")
                    if c.total >= (result.replies[k]?.1.total ?? 0) { result.replies[k] = (key,c) }
                } else {result.add(key,c)}
            }
        }
        // Discard oversized lines without retaining the whole session.
        let limit = 8 * 1024 * 1024
        var unread=max(0,stamp.size-Int(try handle.offset()))
        while unread>0, let chunk = try handle.read(upToCount:min(unread,262144)), !chunk.isEmpty {
            unread-=chunk.count
            buffer.append(chunk)
            var index = buffer.startIndex
            func newline(_ start:Int)->Int? {
                guard start<buffer.endIndex else{return nil}
                return buffer.withUnsafeBytes{ raw->Int? in
                    guard let base=raw.baseAddress else{return nil}
                    let pointer=base.advanced(by:start-buffer.startIndex)
                    guard let found=memchr(pointer,10,buffer.endIndex-start) else{return nil}
                    return start+pointer.distance(to:UnsafeRawPointer(found))
                }
            }
            while let end = newline(index) {
                if !skip && end-index < limit {
                    autoreleasepool { process(buffer[index..<end]) }
                }
                skip = false
                index = end+1
            }
            if index != buffer.startIndex {buffer.removeSubrange(buffer.startIndex..<index)}
            if buffer.count >= limit { buffer.removeAll(keepingCapacity:false);skip = true }
        }
        result.complete = !skip && unread==0 && buffer.isEmpty
        if !skip && !buffer.isEmpty {process(buffer)}
        if result.complete {
            let n = min(stamp.size,160)
            try handle.seek(toOffset:UInt64(stamp.size-n))
            result.boundary = try handle.read(upToCount:n)?.hashValue ?? 0
        }
        result.last=previous
        result.model=current
        result.limits=Quota.latest(result.limits,now:today)
        return result
    }
    func collect(now: Date = Date()) -> Feed {
        let current = Calendar.current
        let first = current.startOfDay(for:now)
        if today != first || current.timeZone != calendar.timeZone {
            cache.removeAll()
            dates.timeZone = current.timeZone
        }
        calendar = current
        today = first
        cutoff = calendar.date(byAdding:.day,value:-29,to:today)!
        var result = FileTotals()
        var seen = Set<URL>()
        var failed = 0
        let attrs: Set<URLResourceKey> = [.contentModificationDateKey,.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey]
        func merge(_ url:URL, _ source:Int) {
            guard url.pathExtension == (source==2 ? "db":"jsonl"), seen.insert(url).inserted else { return }
            do {
                let a = try url.resourceValues(forKeys:attrs)
                guard a.isRegularFile == true, a.isSymbolicLink != true else {return}
                var stamp = Stamp(date:a.contentModificationDate ?? .distantPast,size:a.fileSize ?? 0)
                if source == 2 {
                    let wal=try? URL(fileURLWithPath:url.path+"-wal").resourceValues(forKeys:attrs)
                    stamp.wal=wal?.contentModificationDate;stamp.walSize=wal?.fileSize ?? 0
                }
                if max(stamp.date,stamp.wal ?? .distantPast) < cutoff {return}
                stamp.inode=(try? fm.attributesOfItem(atPath:url.path)[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
                if cache[url]?.stamp != stamp {
                    cache[url] = Cached(stamp:stamp,data:try read(url,source:source,stamp:stamp))
                }
                guard let info = cache[url]?.data else { return }
                result.limits.append(contentsOf:info.limits)
                for (key,count) in info.totals {result.add(key,count)}
                for (id,pair) in info.replies where pair.1.total > (result.replies[id]?.1.total ?? 0) {
                    result.replies[id] = pair
                }
            } catch {failed += 1}
        }
        for (relative,source) in [(".codex/sessions",0),(".codex/archived_sessions",0),(".claude/projects",1),
                                  ("Library/Application Support/Claude/local-agent-mode-sessions",1),
                                  ("Library/Application Support/Claude/claude-code-sessions",1),
                                  (".gemini/antigravity/conversations",2),(".gemini/antigravity-cli/conversations",2)] {
            let root = home.appendingPathComponent(relative)
            guard fm.fileExists(atPath:root.path) else {continue}
            if let list = fm.enumerator(at:root,includingPropertiesForKeys:Array(attrs),options:[],errorHandler:{_,_ in failed += 1;return true}) {
                for case let url as URL in list {merge(url,source)}
            } else {failed += 1}
        }
        if let data=try? Data(contentsOf:Quota.claudeURL(home:home)),let info=try? JSONDecoder().decode([Quota].self,from:data) {
            result.limits.append(contentsOf:info.filter{$0.group==1 && [5,168].contains($0.hours) && (0...100).contains($0.left)})
        }
        cache = cache.filter { seen.contains($0.key) }
        for (_,pair) in result.replies {result.add(pair.0,pair.1)}
        let rows = result.totals.map { k,c in
            Reading(age:calendar.dateComponents([.day],from:k.day,to:today).day ?? 0,source:k.source,
                    model:k.model,input:c.input,cached:c.cached,output:c.output)
        }.sorted { ($0.source,$0.age,$0.model) < ($1.source,$1.age,$1.model) }
        return Feed(rows:rows,failed:failed,time:DateFormatter.localizedString(from:now,dateStyle:.none,timeStyle:.short),quotas:Quota.latest(result.limits,now:now))
    }
}
