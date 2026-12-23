import Foundation
import SQLite3

// Antigravity and agy store model-call counters in gen_metadata. Never request
// the steps.step_payload column, conversation text, or any authentication store.
enum Antigravity {
    struct Event {
        var date:Date
        var model:String
        var count:Count
        var response:String?
    }
    enum Failure:Error {case unreadable, schema, interrupted}
    private static func scan(_ db:OpaquePointer, query:String, _ visit:(Int,Data)->Void) throws {
        var stmt:OpaquePointer?
        defer {sqlite3_finalize(stmt)}
        guard sqlite3_prepare_v2(db,query,-1,&stmt,nil)==SQLITE_OK else { throw Failure.schema }
        while true {
            switch sqlite3_step(stmt){
            case SQLITE_DONE:return
            case SQLITE_ROW:
                let length=Int(sqlite3_column_bytes(stmt,1))
                guard length>0, length<=8*1024*1024,let ptr=sqlite3_column_blob(stmt,1) else {continue}
                visit(Int(sqlite3_column_int64(stmt,0)),Data(bytes:ptr,count:length))
            default:throw Failure.interrupted
            }
        }
    }
    static func events(url:URL) throws -> [Event] {
        // Antigravity removes the -wal file on a clean exit, and the system SQLite
        // cannot open such a database read-only. Nothing is pending in that state,
        // so read the main file as immutable instead of creating files next to it.
        let wal=url.path+"-wal"
        let idle = !FileManager.default.fileExists(atPath:wal)
        let target=idle ? url.absoluteURL.absoluteString+"?immutable=1":url.path
        let flags=SQLITE_OPEN_READONLY|SQLITE_OPEN_NOFOLLOW|(idle ? SQLITE_OPEN_URI:0)
        var handle:OpaquePointer?
        defer {if let h=handle {sqlite3_close(h)}}
        guard sqlite3_open_v2(target,&handle,flags,nil)==SQLITE_OK, let db=handle else {throw Failure.unreadable}
        sqlite3_busy_timeout(db,180)
        sqlite3_exec(db,"PRAGMA query_only=ON; PRAGMA trusted_schema=OFF; BEGIN",nil,nil,nil)
        defer {sqlite3_exec(db,"ROLLBACK",nil,nil,nil)}
        var times = [Int:Date](), turns = [String:Date]()
        try scan(db,query:"SELECT idx, metadata FROM steps ORDER BY idx") { index, data in
            guard let meta=Wire(data,keeping:[1,12]),let stamp=meta.child(1,[1]),
                  let seconds=stamp.values[1],(1_500_000_000...4_100_000_000).contains(seconds) else {return}
            let time=Date(timeIntervalSince1970:TimeInterval(seconds))
            times[index]=time
            if let id=meta.string(12), turns[id]==nil { turns[id]=time }
        }
        var events=[Event]()
        var hasUsage=false
        try scan(db,query:"SELECT idx, data FROM gen_metadata ORDER BY idx") { _, data in
            guard let root=Wire(data,keeping:[1,4]), let chat=root.child(1,[4,19,20]),
                  let usage=chat.child(4,[2,3,4,5,9,10,11]) else {return}
            func value(_ key:Int)->Int {min(1_000_000_000_000,usage.values[key] ?? 0)}
            // Field 1 is a model enum. Field 3 already includes thinking tokens.
            let output=max(value(3),value(9)+value(10))
            let count=Count(input:value(2)+value(4), cached:value(5),output:output)
            guard count.total>0 else {return}
            hasUsage=true
            var time:Date?
            for raw in chat.blocks[20] ?? [] {
                if let tag=Wire(raw,keeping:[1,2]),tag.string(1)=="last_step_index",
                   let key=tag.string(2).flatMap(Int.init),let date=times[key] {time=date;break}
            }
            if time==nil,let id=root.string(4){time=turns[id]}
            // Never assign historical calls to today solely because the DB was modified.
            guard let when=time else {return}
            let model=chat.string(19) ?? "Antigravity"
            events.append(Event(date:when,model:model,count:count,response:usage.string(11)))
        }
        // An immutable read ignores writers. Retry on the next scan if one appeared.
        if idle && FileManager.default.fileExists(atPath:wal) {throw Failure.interrupted}
        if events.isEmpty && hasUsage { throw Failure.schema }
        return events
    }
    // Bounded, nonrecursive protobuf wire reader. Only specified fields survive.
    private struct Wire {
        var values=[Int:Int]()
        var blocks=[Int:[Data]]()
        init?(_ data:Data,keeping wanted:Set<Int>){
            var idx=data.startIndex
            let end=data.endIndex
            func integer()->Int? {
                var value:UInt64=0
                for shift in stride(from:0,through:63,by:7) {
                    guard idx<end else{return nil}
                    let byte=data[idx];idx+=1
                    if shift==63 && byte>1{return nil}
                    value |= UInt64(byte&127) << shift
                    if byte<128{return Int(clamping:value)}
                }
                return nil
            }
            while idx<end {
                guard let tag=integer(),tag>=8 else{return nil}
                let key=tag>>3
                switch tag&7 {
                case 0:
                    guard let n=integer() else{return nil}
                    if wanted.contains(key){values[key]=n}
                case 1,5:
                    let count=(tag&7)==1 ? 8:4
                    guard count<=end-idx else{return nil}
                    idx+=count
                case 2:
                    guard let length=integer(),length<=end-idx else{return nil}
                    if wanted.contains(key), (blocks[key]?.count ?? 0)<1024 {
                        blocks[key,default:[]].append(data[idx..<(idx+length)])
                    }
                    idx+=length
                default:return nil
                }
            }
        }
        func string(_ n:Int)->String? {
            guard let d=blocks[n]?.first,!d.isEmpty,d.count<=256 else{return nil}
            return String(data:d,encoding:.utf8)
        }
        func child(_ n:Int,_ keys:Set<Int>)->Wire? {
            guard let d=blocks[n]?.first else{return nil}
            return Wire(d,keeping:keys)
        }
    }
}
