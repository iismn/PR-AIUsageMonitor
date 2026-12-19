import Foundation

// A short-lived launch snapshot. Never store conversation text, session IDs,
// file paths, raw command output, model IDs or credentials.
struct Recent {
    private let store:UserDefaults
    init(store:UserDefaults = .standard) { self.store=store }
    private func put<T: Encodable>(_ value:T,key:String,now:Date){
        if let data=try? JSONEncoder().encode(value){
            store.set(data,forKey:key)
            store.set(now,forKey:key+"Stamp")
        }
    }
    private func get(_ key:String,now:Date)->Any? {
        guard let stamp=store.object(forKey:key+"Stamp") as? Date,
              (0...300).contains(now.timeIntervalSince(stamp)),
              Calendar.current.isDate(now,inSameDayAs:stamp),
              let data=store.data(forKey:key) else {clear(key);return nil}
        return try? JSONSerialization.jsonObject(with:data)
    }
    private func clear(_ key:String){
        store.removeObject(forKey:key)
        store.removeObject(forKey:key+"Stamp")
    }
    func clearAll() {clear("LastTotals");clear("LastLimits")}
    func save(feed:Feed,now:Date=Date()){
        var sum=[Int:Count]()
        for row in feed.rows {
            let key=row.source*100+row.age
            sum[key]=(sum[key] ?? Count())+Count(input:row.input,cached:row.cached,output:row.output)
        }
        let rows=sum.map {key,c in
            Reading(age:key%100,source:key/100,model:"",input:c.input,cached:c.cached,output:c.output)
        }
        put(Feed(rows:rows,failed:feed.failed,time:feed.time,quotas:feed.quotas),key:"LastTotals",now:now)
    }
    func save(quotas:[Quota],now:Date=Date()){
        if quotas.isEmpty {clear("LastLimits");return}
        put(quotas,key:"LastLimits",now:now)
    }
    func load(now:Date=Date())->[String:Any] {
        var result=[String:Any]()
        if let feed=get("LastTotals",now:now){result["feed"]=feed}
        if let quotas=get("LastLimits",now:now){result["agy"]=quotas}
        return result
    }
}
