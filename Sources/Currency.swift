import Foundation

// Reference USD/KRW is derived from the two ECB observations for the same day.
struct ReferenceRate: Codable {
    let day:String
    let won:Double
    static let seed=ReferenceRate(day:"2026-12-18",won:1439.74/1.0704)
    static var current:ReferenceRate {
        if let data=UserDefaults.standard.data(forKey:"ReferenceRate"),let rate=try? JSONDecoder().decode(Self.self,from:data),rate.won>0,rate.day>=seed.day {return rate}
        return seed
    }
    static func parse(_ data:Data)->ReferenceRate? {
        guard data.count<128_000,let text=String(data:data,encoding:.utf8) else {return nil}
        func match(_ pattern:String)->String? {
            guard let reg=try? NSRegularExpression(pattern:pattern),let first=reg.firstMatch(in:text,range:NSRange(text.startIndex...,in:text)),
                  let range=Range(first.range(at:1),in:text) else {return nil}
            return String(text[range])
        }
        guard let day=match(#"time=['"]([0-9]{4}-[0-9]{2}-[0-9]{2})['"]"#),
              let usd=match(#"currency=['"]USD['"]\s+rate=['"]([0-9.]+)"#).flatMap(Double.init),
              let krw=match(#"currency=['"]KRW['"]\s+rate=['"]([0-9.]+)"#).flatMap(Double.init),
              (100...10000).contains(krw/usd) else {return nil}
        return ReferenceRate(day:day,won:krw/usd)
    }
    static func refresh() async -> ReferenceRate? {
        let url=URL(string:"https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml")!
        let session=URLSession(configuration:.ephemeral)
        defer {session.finishTasksAndInvalidate()}
        guard let (bytes,response)=try? await session.data(for:URLRequest(url:url,timeoutInterval:9)),
              (response as? HTTPURLResponse)?.statusCode==200,let obs=parse(bytes),obs.day>=current.day else {return nil}
        if let data=try? JSONEncoder().encode(obs){UserDefaults.standard.set(data,forKey:"ReferenceRate")}
        return obs
    }
}
