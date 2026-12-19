import Foundation
import SQLite3
enum AGTest {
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
        print("PASS Antigravity SQLite, malformed input, response dedup, Claude Code status line privacy")
    }
}
