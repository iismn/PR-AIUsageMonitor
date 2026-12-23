import Foundation
import SQLite3
enum AGTest {
    static func claudeUsage() throws {
        let iso=ISO8601DateFormatter()
        func read(_ lines:[String],_ now:String,error:Bool=false) throws -> [Quota] {
            let body:[String:Any]=["is_error":error,"result":(["You are using your subscription",""]+lines).joined(separator:"\n")]
            return Quota.fromClaude(try JSONSerialization.data(withJSONObject:body),at:iso.date(from:now)!)
        }
        func at(_ s:String)->Double {iso.date(from:s)!.timeIntervalSince1970}
        let lines=["Current session: 18% used · resets Dec 23 at 1:30pm (Asia/Seoul)","Current week (all models): 4% used · resets Dec 29 at 7pm (Asia/Seoul)","Current week (Fable): 60% used · resets Dec 29 at 7pm (Asia/Seoul)"]
        let q=try read(lines,"2026-12-23T00:34:00Z")
        precondition(q.map{$0.hours}==[5,168] && q.map{$0.left}==[82,96] && q.allSatisfy{$0.group==1})
        precondition(q.map{$0.reset}==[at("2026-12-23T04:30:00Z"),at("2026-12-29T10:00:00Z")])
        let year=try read(["Current week (all models): 9% used · resets Jan 2, 2027 at 12am (UTC)"],"2026-12-30T00:00:00Z")
        precondition(year.map{$0.reset}==[at("2027-01-02T00:00:00Z")])
        let short=try read(["Current session: 9% used · resets 1:05am (UTC)"],"2026-12-30T23:00:00Z")
        precondition(short.map{$0.reset}==[at("2026-12-31T01:05:00Z")])
        // Expired windows, windows without a reset time, errors and other text give nothing.
        let expired=try read(lines,"2027-01-01T00:00:00Z")
        let vague=try read(["Current session: 0% used","Current session: 5% used · resets soon (UTC)"],"2026-12-23T00:00:00Z")
        let failed=try read(lines,"2026-12-23T00:34:00Z",error:true)
        precondition(expired.isEmpty && vague.isEmpty && failed.isEmpty && Quota.fromClaude(Data("x".utf8)).isEmpty)
    }
    static func run(home:URL,now:Date) throws {
        func varint(_ v:Int)->[UInt8] {
            var n=v, a=[UInt8]()
            while n>=128 {a.append(UInt8(n&127)+128);n>>=7}
            a.append(UInt8(n));return a
        }
        func n(_ key:Int,_ value:Int)->[UInt8] { varint(key*8)+varint(value) }
        func b(_ key:Int,_ bytes:[UInt8])->[UInt8] {varint(key*8+2)+varint(bytes.count)+bytes}
        func s(_ k:Int,_ t:String)->[UInt8] {b(k,Array(t.utf8))}
        func hex(_ bytes:[UInt8])->String{bytes.map{String(format:"%02x",$0)}.joined()}
        let dir=home.appendingPathComponent(".gemini/antigravity/conversations")
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        let url=dir.appendingPathComponent("sample.db")
        var db:OpaquePointer?
        let code=sqlite3_open(url.path,&db)
        precondition(code==SQLITE_OK)
        defer {sqlite3_close(db)}
        let stamp=b(1,n(1,Int(now.timeIntervalSince1970)))
        let tag=b(20,s(1,"last_step_index")+s(2,"4"))
        var usage=n(1,999)+n(2,123)+n(3,34)+n(5,456)
        usage+=n(9,10)+n(10,24)+s(11,"reply")
        let gen=b(1,b(4,usage)+s(19,"demo-model")+tag)
        let sql="""
        CREATE TABLE steps(idx INTEGER, metadata BLOB);
        CREATE TABLE gen_metadata(idx INTEGER, data BLOB);
        INSERT INTO steps VALUES(4,X'\(hex(stamp))');
        INSERT INTO gen_metadata VALUES (1,X'\(hex(gen))'),(2,X'\(hex(gen))'),(3,X'02ff01');
        """
        let ok=sqlite3_exec(db,sql,nil,nil,nil)
        precondition(ok==SQLITE_OK)
        let rows=UsageReader(home:home).collect(now:now).rows.filter{$0.source==2}
        precondition(rows.count==1 && rows[0].input==123 && rows[0].cached==456 && rows[0].output==34 && rows[0].model=="demo-model")
        // A WAL database that was closed cleanly has no -wal file left.
        let closed=dir.appendingPathComponent("closed #1.db")
        var other:OpaquePointer?
        precondition(sqlite3_open(closed.path,&other)==SQLITE_OK)
        var keep:Int32=0
        sqlite3_file_control(other,nil,SQLITE_FCNTL_PERSIST_WAL,&keep)
        let second=b(1,b(4,n(2,7)+n(3,2)+s(11,"other"))+s(19,"closed-model")+tag)
        precondition(sqlite3_exec(other,"PRAGMA journal_mode=WAL;"+sql.replacingOccurrences(of:hex(gen),with:hex(second)),nil,nil,nil)==SQLITE_OK)
        precondition(sqlite3_close(other)==SQLITE_OK && !FileManager.default.fileExists(atPath:closed.path+"-wal"))
        let both=UsageReader(home:home).collect(now:now)
        precondition(both.failed==0 && both.rows.contains{$0.model=="closed-model" && $0.input==7 && $0.output==2})
        precondition(!FileManager.default.fileExists(atPath:closed.path+"-wal"))
        try claudeUsage()
        let end=now.timeIntervalSince1970+3600
        let line=Data(#"{"rate_limits":{"five_hour":{"used_percentage":11,"resets_at":\#(end)},"seven_day":{"used_percentage":85,"resets_at":\#(end)}},"model":{"id":"do-not-save"}}"#.utf8)
        _=try Quota.saveClaude(line,home:home)
        let limits=UsageReader(home:home).collect(now:now).quotas.filter{$0.group==1}
        precondition(limits.map{$0.left}==[89,15])
        let saved=try String(contentsOf:Quota.claudeURL(home:home),encoding:.utf8)
        precondition(!saved.contains("do-not-save"))
        let link=ClaudeLink(home:home,binary:home.appendingPathComponent("Token Dot"))
        try link.set(true)
        precondition(link.installed)
        try link.set(false)
        precondition(!link.installed)
        let old=Data(#"{"statusLine":{"type":"command","command":"existing action"}}"#.utf8)
        try old.write(to:link.url)
        do {try link.set(true);preconditionFailure()}catch ClaudeLink.LinkError.unavailable{}
        let after=try Data(contentsOf:link.url)
        precondition(after==old)
        let xml=Data("<Cube time='2026-10-01'><Cube currency='USD' rate='1.2'/><Cube currency='KRW' rate='1560'/></Cube>".utf8)
        precondition(ReferenceRate.parse(xml)?.won==1300 && ReferenceRate.parse(Data())==nil)
        let suite="ws.iismn.TokenDot.check."+UUID().uuidString
        let store=UserDefaults(suiteName:suite)!
        defer{store.removePersistentDomain(forName:suite)}
        let recent=Recent(store:store)
        let example=Reading(age:0,source:2,model:"private-model",input:123,cached:3,output:10)
        recent.save(feed:Feed(rows:[example,example],failed:0,time:"now",quotas:[]),now:now)
        recent.save(quotas:limits,now:now)
        let result=recent.load(now:now)
        let first=(result["feed"] as? [String:Any])?["rows"] as? [[String:Any]]
        precondition(first?.count==1 && first?[0]["input"] as? Int==246 && first?[0]["model"] as? String=="")
        precondition(result["agy"] != nil)
        precondition(recent.load(now:now.addingTimeInterval(301)).isEmpty)
        print("PASS cached totals and limits, no identifiers, expiration")
        print("PASS USD/KRW, Claude link/unlink, protect existing settings")
        print("PASS closed Antigravity database, Claude Code /usage limits")
        print("PASS Antigravity SQLite, malformed input, response dedup, Claude Code status line privacy")
    }
}
