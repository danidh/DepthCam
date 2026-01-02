//
//  MetalView.swift
//  DepthCam
//
//  Created by Dani de Haard on 31/12/2025.
//

import SwiftUI
import MetalKit

struct MetalView: UIViewRepresentable {
    var pixelBuffer: CVPixelBuffer?
    var isRecording: Bool
    var format: RecordingFormat

    func makeCoordinator() -> Renderer {
        Renderer(metalKitView: MTKView())!
    }

    func makeUIView(context: Context) -> MTKView {
        let mtkView = MTKView()
        mtkView.device = context.coordinator.device
        mtkView.delegate = context.coordinator
        
        mtkView.depthStencilPixelFormat = .depth32Float
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        mtkView.framebufferOnly = false
        
        return mtkView
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.currentPixelBuffer = pixelBuffer
        context.coordinator.recordingFormat = format
        
        if isRecording && !context.coordinator.isRecording {
            context.coordinator.startRecording()
        } else if !isRecording && context.coordinator.isRecording {
            context.coordinator.stopRecording()
        }
    }
}
