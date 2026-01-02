//
//  DepthCameraManager.swift
//  DepthCam
//
//  Created by Dani de Haard on 17/12/2025.
//

import Foundation
import AVFoundation
import Combine
import CoreGraphics

final class CaptureDelegate: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureDepthDataOutputDelegate {

    var onVideoFrame: (() -> Void)?
    var onDepthFrame: ((AVDepthData) -> Void)?

    nonisolated func captureOutput(_ output: AVCaptureOutput,
                                   didOutput sampleBuffer: CMSampleBuffer,
                                   from connection: AVCaptureConnection) {
        Task { @MainActor in
            self.onVideoFrame?()
        }
    }

    nonisolated func depthDataOutput(_ output: AVCaptureDepthDataOutput,
                                     didOutput depthData: AVDepthData,
                                     timestamp: CMTime,
                                     connection: AVCaptureConnection) {
        Task { @MainActor in
            self.onDepthFrame?(depthData)
        }
    }
}

final class DepthCameraManager: NSObject, ObservableObject, @unchecked Sendable {

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "DepthCam.session")

    private let videoOutput = AVCaptureVideoDataOutput()
    private let depthOutput = AVCaptureDepthDataOutput()

    private let videoQueue = DispatchQueue(label: "DepthCam.video")
    private let depthQueue = DispatchQueue(label: "DepthCam.depth")
    
    private let captureDelegate = CaptureDelegate()
    
    @Published var currentDepthBuffer: CVPixelBuffer? = nil

    override init() {
        super.init()
        sessionQueue.async {
            self.configureSession()
            
            self.captureDelegate.onVideoFrame = {
                print("🎥 Video frame received")
            }

            self.captureDelegate.onDepthFrame = { depthData in
                // FIX: Convert to Float32 so the Renderer/Shader can read it correctly
                let convertedDepth = depthData.converting(toDepthDataType: kCVPixelFormatType_DepthFloat32)
                self.currentDepthBuffer = convertedDepth.depthDataMap
            }
        }
    }

    private func configureSession() {
        session.beginConfiguration()
        session.sessionPreset = .vga640x480

        // Use Front TrueDepth Camera (as in your provided code)
        guard let device = AVCaptureDevice.default(.builtInTrueDepthCamera, for: .video, position: .front) else {
            print("❌ TrueDepth camera not available")
            return
        }

        do {
            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) {
                session.addInput(input)
            }
        } catch {
            print("❌ Failed to create camera input:", error)
            return
        }
        
        // Depth Format Selection
        do {
            try device.lockForConfiguration()
            let depthFormats = device.activeFormat.supportedDepthDataFormats
            let selectedFormat = depthFormats.first { format in
                let pixelFormat = CMFormatDescriptionGetMediaSubType(format.formatDescription)
                return pixelFormat == kCVPixelFormatType_DepthFloat16 ||
                       pixelFormat == kCVPixelFormatType_DepthFloat32
            }
            
            if let format = selectedFormat {
                device.activeDepthDataFormat = format
            } else if let fallback = depthFormats.first {
                device.activeDepthDataFormat = fallback
            }
            device.unlockForConfiguration()
        } catch {
            print("❌ Failed to lock device:", error)
        }
        
        // Video Output
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(captureDelegate, queue: videoQueue)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }

        // Depth Output
        depthOutput.isFilteringEnabled = false
        depthOutput.setDelegate(captureDelegate, callbackQueue: depthQueue)
        if session.canAddOutput(depthOutput) { session.addOutput(depthOutput) }

        if let depthConnection = depthOutput.connection(with: .depthData) {
            depthConnection.isEnabled = true
        }

        session.commitConfiguration()
    }

    func start() {
        sessionQueue.async {
            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }
}
