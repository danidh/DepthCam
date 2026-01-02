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
    
    // Transform State
    var rotationX: Float = 0
    var rotationY: Float = 0
    var scale: Float = 1.0
    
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
        
        // --- MATRIX LOGIC ---
        let isLandscape = view.bounds.width > view.bounds.height
        
        let aspect: Float
        if isLandscape {
            aspect = Float(9.0 / 16.0)
        } else {
            aspect = Float(recordingFormat.aspectRatio)
        }
        
        let projectionMatrix = simd_float4x4.makePerspective(fovyRadians: Float.pi / 2.5, aspect: aspect, nearZ: 0.1, farZ: 100.0)
        
        // PIVOT LOGIC (The Fix)
        let pivotDepth: Float = 1.5
        
        // 1. Center the pivot point (move 1.5m closer)
        let pivotIn = simd_float4x4.makeTranslation(0, 0, pivotDepth)
        
        // 2. Move it back to its original spot (move 1.5m back)
        // FIX: Removed the extra "-1.0". We don't want to push the camera away!
        let pivotOut = simd_float4x4.makeTranslation(0, 0, -pivotDepth)
        
        let rotX = simd_float4x4.makeRotation(angle: rotationX, axis: simd_float3(1, 0, 0))
        let rotY = simd_float4x4.makeRotation(angle: rotationY, axis: simd_float3(0, 1, 0))
        let rotation = matrix_multiply(rotX, rotY)
        
        let scaleMatrix = simd_float4x4.makeScale(scale, scale, scale)
        
        // Transform Order: Out * Scale * Rotation * In
        let modelView = matrix_multiply(pivotOut, matrix_multiply(scaleMatrix, matrix_multiply(rotation, pivotIn)))
        
        let viewProjection = matrix_multiply(projectionMatrix, modelView)
        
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
    
    static func makeRotation(angle: Float, axis: simd_float3) -> simd_float4x4 {
        let rows = [
            simd_float4(cos(angle) + axis.x*axis.x*(1 - cos(angle)), axis.x*axis.y*(1 - cos(angle)) - axis.z*sin(angle), axis.x*axis.z*(1 - cos(angle)) + axis.y*sin(angle), 0),
            simd_float4(axis.y*axis.x*(1 - cos(angle)) + axis.z*sin(angle), cos(angle) + axis.y*axis.y*(1 - cos(angle)), axis.y*axis.z*(1 - cos(angle)) - axis.x*sin(angle), 0),
            simd_float4(axis.z*axis.x*(1 - cos(angle)) - axis.y*sin(angle), axis.z*axis.y*(1 - cos(angle)) + axis.x*sin(angle), cos(angle) + axis.z*axis.z*(1 - cos(angle)), 0),
            simd_float4(0, 0, 0, 1)
        ]
        return float4x4(rows: rows)
    }
    
    static func makeScale(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        return simd_float4x4(columns: (
            simd_float4(x, 0, 0, 0),
            simd_float4(0, y, 0, 0),
            simd_float4(0, 0, z, 0),
            simd_float4(0, 0, 0, 1)
        ))
    }
}
