import AVFoundation
import WebKit
import AppKit

@MainActor enum Preview {
    static func record(web:WKWebView,folder:URL) async throws {
        let file=folder.appendingPathComponent("TokenDot-\(Int(Date().timeIntervalSince1970)).mp4")
        let writer=try AVAssetWriter(outputURL:file,fileType:.mp4)
        let width=800, height=1184
        let fps:Int32=60
        let input=AVAssetWriterInput(mediaType:.video,outputSettings:[AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:width,AVVideoHeightKey:height,AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:5_500_000,AVVideoExpectedSourceFrameRateKey:Int(fps)]])
        let output=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height])
        writer.add(input)
        guard writer.startWriting() else {throw CheckFailed(message:"start preview")}
        writer.startSession(atSourceTime:.zero)
        // Deterministic display clock for the release preview, using the real view.
        _=try await web.evaluateJavaScript("""
            window.requestAnimationFrame=()=>1;
            window.clock=0;Object.defineProperty(performance,'now',{value:()=>clock});
            TokenDot.language(true);
            const staticSheet=document.createElement('style');staticSheet.textContent='#page.in,.pin.on svg {animation:none!important}';document.head.append(staticSheet);
            true
            """)
        let transitions=[13:"TokenDot.press(-1)",40:"TokenDot.press(0)",77:"TokenDot.press(1)",108:"TokenDot.press(2)",122:"TokenDot.beginPress(2,76)",133:"lift()",154:"TokenDot.endPress(-76)",185:"settings()",223:"$('costTab').click()",265:"fold()"]
        // The scripted actions are timed in thirtieths of a second. Sample
        // between them to keep the motion continuous in the 60 fps demo.
        for frame in 0..<588 {
            let cue=Double(frame)/2
            var action=frame.isMultiple(of:2) ? transitions[frame/2] ?? "" : ""
            if cue>=135 && cue<154 {
                action="TokenDot.movePress(76-152*smooth((\(cue)-134)/19))"
            }
            let time=CMTime(value:Int64(frame),timescale:fps)
            _=try await web.evaluateJavaScript("window.clock=\(time.seconds*1000);step(clock);\(action);step(clock);true")
            let shot=try await web.takeSnapshot(configuration:nil)
            guard let pool=output.pixelBufferPool,let bitmap=shot.cgImage(forProposedRect:nil,context:nil,hints:nil) else{throw CheckFailed(message:"frame")}
            var buffer:CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil,pool,&buffer)
            guard let pixel=buffer else{throw CheckFailed(message:"buffer")}
            CVPixelBufferLockBaseAddress(pixel,[])
            let context=CGContext(data:CVPixelBufferGetBaseAddress(pixel),width:width,height:height,bitsPerComponent:8,bytesPerRow:CVPixelBufferGetBytesPerRow(pixel),space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGBitmapInfo.byteOrder32Little.rawValue|CGImageAlphaInfo.premultipliedFirst.rawValue)!
            context.draw(bitmap,in:CGRect(x:0,y:0,width:width,height:height))
            CVPixelBufferUnlockBaseAddress(pixel,[])
            while !input.isReadyForMoreMediaData {
                if writer.status == .failed {throw CheckFailed(message:"encoding")}
                try await Task.sleep(for:.milliseconds(3))
            }
            guard output.append(pixel,withPresentationTime:time) else{throw CheckFailed(message:"append")}
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else {throw CheckFailed(message:"finish")}
        print("Recorded",file.lastPathComponent)
    }
}
