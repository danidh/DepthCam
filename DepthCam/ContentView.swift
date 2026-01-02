//
//  ContentView.swift
//  DepthCam
//
//  Created by Dani de Haard on 17/12/2025.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var cameraManager = DepthCameraManager()
    @State private var isRecording = false
    @State private var selectedFormat: RecordingFormat = .portrait
    
    // Transform State
    @State private var rotationX: Float = 0.0
    @State private var rotationY: Float = 0.0
    @State private var scale: Float = 1.0        // NEW: Current Zoom
    @State private var baseScale: Float = 1.0    // NEW: Saved Zoom before pinch
    
    // Track previous drag position
    @State private var previousTranslation: CGSize = .zero
    
    var body: some View {
        ZStack {
            // LAYER 1: CAMERA & GESTURES
            GeometryReader { fullGeo in
                let isLandscape = fullGeo.size.width > fullGeo.size.height
                
                ZStack {
                    Color.black
                    
                    // Metal View
                    ZStack {
                        MetalView(pixelBuffer: cameraManager.currentDepthBuffer,
                                  isRecording: isRecording,
                                  format: selectedFormat,
                                  rotationX: rotationX,
                                  rotationY: rotationY,
                                  scale: scale) // NEW
                        
                        .frame(width: isLandscape ? fullGeo.size.height : nil,
                               height: isLandscape ? fullGeo.size.width : nil)
                        
                        .rotationEffect(isLandscape ? .degrees(-90) : .degrees(0))
                        
                        .aspectRatio(isLandscape ? nil : selectedFormat.aspectRatio, contentMode: .fit)
                    }
                    .frame(width: fullGeo.size.width, height: fullGeo.size.height)
                    .clipped()
                    
                    // Gesture Layer
                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(
                            // Combine Drag and Pinch
                            SimultaneousGesture(
                                DragGesture()
                                    .onChanged { value in
                                        let deltaX = Float(value.translation.width - previousTranslation.width)
                                        let deltaY = Float(value.translation.height - previousTranslation.height)
                                        let sensitivity: Float = 0.005
                                        
                                        if isLandscape {
                                            self.rotationY += deltaY * sensitivity
                                            self.rotationX -= deltaX * sensitivity
                                        } else {
                                            self.rotationY += deltaX * sensitivity
                                            self.rotationX += deltaY * sensitivity
                                        }
                                        
                                        self.previousTranslation = value.translation
                                    }
                                    .onEnded { _ in self.previousTranslation = .zero },
                                
                                MagnificationGesture()
                                    .onChanged { value in
                                        // Calculate new scale based on pinch
                                        let newScale = baseScale * Float(value)
                                        // Clamp zoom (0.5x to 5.0x)
                                        self.scale = min(max(newScale, 0.5), 5.0)
                                    }
                                    .onEnded { _ in
                                        // Save scale for next pinch
                                        self.baseScale = self.scale
                                    }
                            )
                        )
                }
            }
            .ignoresSafeArea()
            
            // LAYER 2: UI OVERLAY
            GeometryReader { safeGeo in
                let isLandscape = safeGeo.size.width > safeGeo.size.height
                
                VStack(spacing: 20) {
                    // Top Bar
                    HStack {
                        Text("DepthCam")
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding()
                            .background(Color.black.opacity(0.2))
                            .cornerRadius(8)
                        
                        Spacer()
                        
                        // Reset Button
                        // Shows if Rotated OR Zoomed
                        if abs(rotationX) > 0.01 || abs(rotationY) > 0.01 || abs(scale - 1.0) > 0.01 {
                            Button(action: {
                                withAnimation(.spring()) {
                                    rotationX = 0
                                    rotationY = 0
                                    scale = 1.0      // Reset Zoom
                                    baseScale = 1.0  // Reset Base
                                }
                            }) {
                                Image(systemName: "arrow.counterclockwise")
                                    .font(.title2)
                                    .foregroundColor(.white)
                                    .padding(10)
                                    .background(Color.black.opacity(0.3))
                                    .clipShape(Circle())
                            }
                            .padding(.trailing, 10)
                            .transition(.scale)
                        }
                    }
                    
                    Spacer()
                    
                    // Controls
                    VStack(spacing: 15) {
                        if !isRecording {
                            Picker("Format", selection: $selectedFormat) {
                                ForEach(RecordingFormat.allCases) { format in
                                    Text(format.rawValue).tag(format)
                                }
                            }
                            .pickerStyle(.segmented)
                            .background(Color.white.opacity(0.8))
                            .cornerRadius(8)
                            .padding(.horizontal, 40)
                            .opacity(isLandscape ? 0.0 : 1.0)
                        }
                        
                        Button(action: {
                            isRecording.toggle()
                        }) {
                            ZStack {
                                Circle()
                                    .stroke(Color.white, lineWidth: 4)
                                    .frame(width: 70, height: 70)
                                
                                Circle()
                                    .fill(isRecording ? Color.red : Color.white)
                                    .frame(width: isRecording ? 30 : 60, height: isRecording ? 30 : 60)
                                    .animation(.spring(), value: isRecording)
                            }
                        }
                    }
                    .padding(.bottom, 20)
                }
                .frame(width: safeGeo.size.width, height: safeGeo.size.height)
            }
        }
        .statusBarHidden(true)
        .onAppear {
            cameraManager.start()
        }
    }
}
