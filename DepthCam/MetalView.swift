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
    
    // Bindings
    var rotationX: Float
    var rotationY: Float
    var scale: Float // NEW: Zoom Binding

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MTKView {
        let mtkView = MTKView()
        
        if let renderer = Renderer(metalKitView: mtkView) {
            mtkView.delegate = renderer
            context.coordinator.renderer = renderer
        }
        
        return mtkView
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        guard let renderer = context.coordinator.renderer else { return }
        
        renderer.currentPixelBuffer = pixelBuffer
        renderer.recordingFormat = format
        
        // Pass Transforms
        renderer.rotationX = rotationX
        renderer.rotationY = rotationY
        renderer.scale = scale // NEW
        
        if isRecording && !renderer.isRecording {
            renderer.startRecording()
        } else if !isRecording && renderer.isRecording {
            renderer.stopRecording()
        }
    }
    
    class Coordinator {
        var renderer: Renderer?
    }
}
