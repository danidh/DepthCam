//
//  VideoRecorder.swift
//  DepthCam
//
//  Created by Dani de Haard on 01/01/2026.
//

import AVFoundation
import CoreImage
import Photos
import UIKit

enum RecordingFormat: String, CaseIterable, Identifiable {
    case portrait = "Portrait (9:16)"
    case fullSensor = "Full Sensor (4:3)"
    
    var id: String { self.rawValue }
    
    var size: CGSize {
        switch self {
        case .portrait: return CGSize(width: 1080, height: 1920)
        case .fullSensor: return CGSize(width: 1440, height: 1920)
        }
    }
    
    var aspectRatio: CGFloat { return size.width / size.height }
}

class VideoRecorder: NSObject {
    
    private var assetWriter: AVAssetWriter?
    private var assetWriterInput: AVAssetWriterInput?
    private var pixelBufferAdaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var isRecording = false
    private var startTime: CMTime = .invalid
    private let outputURL: URL
    private var currentSize: CGSize = CGSize(width: 1080, height: 1920)
    
    override init() {
        self.outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("output.mov")
        super.init()
    }
    
    func start(format: RecordingFormat) {
        self.currentSize = format.size
        
        try? FileManager.default.removeItem(at: outputURL)
        
        do {
            assetWriter = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
            
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: currentSize.width,
                AVVideoHeightKey: currentSize.height
            ]
            
            assetWriterInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            assetWriterInput?.expectsMediaDataInRealTime = true
            
            let sourceAttributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: currentSize.width,
                kCVPixelBufferHeightKey as String: currentSize.height
            ]
            
            pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(
                assetWriterInput: assetWriterInput!,
                sourcePixelBufferAttributes: sourceAttributes
            )
            
            if let writer = assetWriter, let input = assetWriterInput {
                if writer.canAdd(input) {
                    writer.add(input)
                    writer.startWriting()
                    writer.startSession(atSourceTime: .zero)
                    isRecording = true
                    startTime = .invalid
                    print("🔴 Recording Started")
                }
            }
        } catch {
            print("❌ Start error: \(error)")
        }
    }
    
    func stop(completion: @escaping (URL) -> Void) {
        guard isRecording, let writer = assetWriter, let input = assetWriterInput else { return }
        isRecording = false
        input.markAsFinished()
        writer.finishWriting {
            DispatchQueue.main.async { completion(self.outputURL) }
        }
    }
    
    func append(texture: MTLTexture, timestamp: Double, isLandscape: Bool) {
        guard isRecording,
              let adaptor = pixelBufferAdaptor,
              adaptor.assetWriterInput.isReadyForMoreMediaData else { return }
        
        let presentationTime: CMTime
        if startTime == .invalid {
            startTime = CMTime(seconds: timestamp, preferredTimescale: 600)
            presentationTime = .zero
        } else {
            let current = CMTime(seconds: timestamp, preferredTimescale: 600)
            presentationTime = current - startTime
        }
        
        if let pixelBuffer = getPixelBuffer(from: texture, isLandscape: isLandscape) {
            adaptor.append(pixelBuffer, withPresentationTime: presentationTime)
        }
    }
    
    private let ciContext = CIContext()
    
    private func getPixelBuffer(from texture: MTLTexture, isLandscape: Bool) -> CVPixelBuffer? {
        guard let pool = pixelBufferAdaptor?.pixelBufferPool else { return nil }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        guard let pixelBuffer = buffer else { return nil }
        
        // FIX: Changed 'var' to 'let' to fix warning
        if let ciImage = CIImage(mtlTexture: texture, options: nil) {
            
            // In Landscape, the shader renders upright for the screen.
            // We scale/center to fit the file content.
            
            let scaleX = currentSize.width / ciImage.extent.width
            let scaleY = currentSize.height / ciImage.extent.height
            let scale = max(scaleX, scaleY)
            
            let transform = CGAffineTransform(scaleX: scale, y: -scale)
                .translatedBy(x: 0, y: -ciImage.extent.height)

            var outputImage = ciImage.transformed(by: transform)
            
            let originX = (outputImage.extent.width - currentSize.width) / 2.0
            let originY = (outputImage.extent.height - currentSize.height) / 2.0
            outputImage = outputImage.transformed(by: CGAffineTransform(translationX: -originX, y: -originY))

            ciContext.render(outputImage,
                             to: pixelBuffer,
                             bounds: CGRect(origin: .zero, size: currentSize),
                             colorSpace: CGColorSpaceCreateDeviceRGB())
            return pixelBuffer
        }
        return nil
    }
    
    func saveToPhotoLibrary(url: URL) {
        PHPhotoLibrary.requestAuthorization { status in
            if status == .authorized || status == .limited {
                PHPhotoLibrary.shared().performChanges({
                    PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
                })
            }
        }
    }
}
