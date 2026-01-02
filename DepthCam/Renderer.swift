//
//  Renderer.swift
//  DepthCam
//
//  Created by Dani de Haard on 31/12/2025.
//

import MetalKit
import CoreVideo

struct Uniforms {
    var width: Float
    var height: Float
    var viewProjectionMatrix: simd_float4x4
}

class Renderer: NSObject, MTKViewDelegate {
    var device: MTLDevice
    var commandQueue: MTLCommandQueue
    var pipelineState: MTLRenderPipelineState
    var textureCache: CVMetalTextureCache?
    
    var currentPixelBuffer: CVPixelBuffer?
    var recordingFormat: RecordingFormat = .portrait
    var isRecording = false
    var videoRecorder = VideoRecorder()
    
    init?(metalKitView: MTKView) {
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        self.device = device
        self.commandQueue = device.makeCommandQueue()!
        
        metalKitView.device = device
        metalKitView.colorPixelFormat = .bgra8Unorm
        metalKitView.depthStencilPixelFormat = .depth32Float
        metalKitView.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        metalKitView.framebufferOnly = false
        
        let library = device.makeDefaultLibrary()!
        let vertexFunc = library.makeFunction(name: "vertexShader")
        let fragmentFunc = library.makeFunction(name: "fragmentShader")
        
        let pipelineDescriptor = MTLRenderPipelineDescriptor()
        pipelineDescriptor.vertexFunction = vertexFunc
        pipelineDescriptor.fragmentFunction = fragmentFunc
        pipelineDescriptor.colorAttachments[0].pixelFormat = metalKitView.colorPixelFormat
        pipelineDescriptor.depthAttachmentPixelFormat = metalKitView.depthStencilPixelFormat
        
        do { self.pipelineState = try device.makeRenderPipelineState(descriptor: pipelineDescriptor) }
        catch { return nil }
        
        super.init()
        CVMetalTextureCacheCreate(nil, nil, device, nil, &textureCache)
    }
    
    func startRecording() {
        isRecording = true
        videoRecorder.start(format: recordingFormat)
    }
    
    func stopRecording() {
        isRecording = false
        videoRecorder.stop { url in
            print("💾 Saved to: \(url)")
            self.videoRecorder.saveToPhotoLibrary(url: url)
        }
    }
    
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    
    func draw(in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let descriptor = view.currentRenderPassDescriptor,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let renderEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else { return }
              
        guard let pixelBuffer = currentPixelBuffer,
              let textureCache = textureCache else {
            renderEncoder.endEncoding()
            commandBuffer.present(drawable)
            commandBuffer.commit()
            return
        }
        
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        
        var cvTexture: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, textureCache, pixelBuffer, nil, .r32Float, width, height, 0, &cvTexture)
        
        guard let cvTextureUnwrapped = cvTexture,
              let depthTexture = CVMetalTextureGetTexture(cvTextureUnwrapped) else {
            renderEncoder.endEncoding()
            commandBuffer.present(drawable)
            commandBuffer.commit()
            return
        }
        
        renderEncoder.setRenderPipelineState(pipelineState)
        renderEncoder.setFragmentTexture(depthTexture, index: 0)
        renderEncoder.setVertexTexture(depthTexture, index: 0)
        
        // --- ASPECT RATIO LOGIC ---
        let isLandscape = view.bounds.width > view.bounds.height
        
        // 1. Calculate Aspect Ratio
        let aspect: Float
        if isLandscape {
            // In Landscape, the view is internally TALL (because we swap dimensions in ContentView).
            // So we feed it the Portrait ratio (9:16).
            // When ContentView rotates this -90 degrees, it becomes a perfect 16:9 Landscape.
            aspect = Float(9.0 / 16.0)
        } else {
            // In Portrait, we obey the buttons.
            aspect = Float(recordingFormat.aspectRatio)
        }
        
        let projectionMatrix = simd_float4x4.makePerspective(fovyRadians: Float.pi / 2.5, aspect: aspect, nearZ: 0.1, farZ: 100.0)
        let viewMatrix = simd_float4x4.makeTranslation(0, 0, -1.0)
        let viewProjection = matrix_multiply(projectionMatrix, viewMatrix)
        
        var uniforms = Uniforms(width: Float(width),
                                height: Float(height),
                                viewProjectionMatrix: viewProjection)
        
        renderEncoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        
        renderEncoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: width * height)
        renderEncoder.endEncoding()
        
        if isRecording {
            videoRecorder.append(texture: drawable.texture, timestamp: CACurrentMediaTime(), isLandscape: isLandscape)
        }
        
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}

extension simd_float4x4 {
    static func makeTranslation(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        var matrix = matrix_identity_float4x4
        matrix.columns.3 = simd_float4(x, y, z, 1)
        return matrix
    }
    
    static func makePerspective(fovyRadians: Float, aspect: Float, nearZ: Float, farZ: Float) -> simd_float4x4 {
        let ys = 1 / tanf(fovyRadians * 0.5)
        let xs = ys / aspect
        let zs = farZ / (nearZ - farZ)
        return simd_float4x4(columns: (
            simd_float4(xs,  0, 0,   0),
            simd_float4( 0, ys, 0,   0),
            simd_float4( 0,  0, zs, -1),
            simd_float4( 0,  0, zs * nearZ, 0)
        ))
    }
}
