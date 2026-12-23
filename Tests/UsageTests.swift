import Foundation
@main enum Test {
 static func main() throws {
  let fm = FileManager.default
  let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer {try? fm.removeItem(at:root)}
  let codex = root.appendingPathComponent(".codex/sessions/day")
  let claude = root.appendingPathComponent(".claude/projects/test")
  for url in [codex,claude] {try fm.createDirectory(at:url,withIntermediateDirectories:true)}
  let log = codex.appendingPathComponent("test.jsonl")

  let reader = UsageReader(home:root)
  let now = Date()
  let iso = ISO8601DateFormatter()
  let previous = Calendar.current.date(byAdding:.day,value:-2,to:now)!
  let old = Calendar.current.date(byAdding:.day,value:-32,to:now)!
  func cod(_ when: Date, _ input:Int, _ cached:Int, _ output:Int) -> String {
   #"{"timestamp":"\#(iso.string(from:when))","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":\#(input),"cached_input_tokens":\#(cached),"output_tokens":\#(output),"reasoning_output_tokens":3}}}}"#
  }
  let session = [#"{"type":"turn_context","payload":{"model":"example"}}"#,cod(old,5,2,3),cod(previous,20,3,8),cod(now,50,15,20),cod(now,50,15,20)].joined(separator:"\n")
  try session.write(to:log,atomically:true,encoding:.utf8)
  let reply = #"{"type":"assistant","timestamp":"\#(iso.string(from:now))","message":{"id":"m1","model":"a","usage":{"input_tokens":45,"cache_read_input_tokens":30,"cache_creation_input_tokens":6,"output_tokens":10}}}"#
  for i in [0,1] {try reply.write(to:claude.appendingPathComponent("\(i).jsonl"),atomically:true,encoding:.utf8)}
  for _ in 1...2 {
    let report = reader.collect(now:now)
    let rows = report.rows
    precondition(rows.count==3 && report.failed==0)
    precondition(rows[0].model=="example" && rows[0].age==0 && rows[0].input==18 && rows[0].cached==12 && rows[0].output==12)
    precondition(rows[1].age==2 && rows[1].input==14 && rows[1].cached==1)
    precondition(rows[2].input==51 && rows[2].cached==30 && rows[2].output==10)
  }
  try (session+"\n"+cod(now,70,20,25)).write(to:log,atomically:true,encoding:.utf8)
  let changed = reader.collect(now:now)
  precondition(changed.rows.count==3 && changed.rows[0].input==33 && changed.failed==0)
  print("PASS daily deltas, cached/reasoning, duplicate messages, rollover, changed files")
  let stream = try FileHandle(forWritingTo:log)
  try stream.seekToEnd()
  for i in 1...3 {
    try stream.write(contentsOf:Data(("\n"+cod(now,70+i,20,25)+"\n").utf8))
    let delta = reader.collect(now:now)
    precondition(delta.rows[0].input==33+i && delta.failed==0)
  }
  try stream.close()
  try (cod(now,35,2,1)+"\n").write(to:log,atomically:true,encoding:.utf8)
  let rotated=reader.collect(now:now)
  precondition(rotated.rows[0].input==33 && rotated.rows.count==2)
  print("PASS append-only reads and replacement")
  try AGTest.run(home:root,now:now)
  if CommandLine.arguments.contains("--check-local") {
    print("Claude Code quotas",Quota.fetchClaude().map{[$0.hours,Int($0.left.rounded())]})
    let q=Quota.fetchAGY()
    print("Antigravity quotas",q.map{[$0.group,$0.hours,Int($0.left.rounded())]})
    let reader = UsageReader()
    for _ in 0..<2 {
        let start = Date()
        let feed = reader.collect()
        print("live buckets", feed.rows.count, "today", feed.rows.filter{$0.age==0}.count, "quota windows", feed.quotas.map{$0.hours},"errors",feed.failed,"time",Date().timeIntervalSince(start))
    }
  }
 }
}
