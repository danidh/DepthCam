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
    
    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            
            ZStack {
                Color.black.ignoresSafeArea()
                
                // METAL VIEW CONTAINER
                // We wrap it to center it, preventing layout issues with the buttons
                ZStack {
                    MetalView(pixelBuffer: cameraManager.currentDepthBuffer,
                              isRecording: isRecording,
                              format: selectedFormat)
                        // LOGIC:
                        // LANDSCAPE: Force frame to swapped screen dimensions (since we rotate -90).
                        // PORTRAIT: Remove hard frame constraints. Let aspect ratio drive the height.
                        .frame(width: isLandscape ? geo.size.height : nil,
                               height: isLandscape ? geo.size.width : nil)
                        
                        // Rotate -90 in Landscape to fit the vertical sensor data into the horizontal screen
                        .rotationEffect(isLandscape ? .degrees(-90) : .degrees(0))
                        
                        // Apply Aspect Ratio (Ignored in Landscape since we forced the frame)
                        .aspectRatio(isLandscape ? nil : selectedFormat.aspectRatio, contentMode: .fit)
                }
                .frame(width: geo.size.width, height: geo.size.height) // Container fills screen
                .clipped()
                
                // UI OVERLAY
                VStack(spacing: 20) {
                    // Top Bar
                    HStack {
                        Text("DepthCam")
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding()
                        Spacer()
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
                            // Hide picker completely in landscape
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
                    .padding(.bottom, 40)
                }
            }
        }
        .ignoresSafeArea()
        .onAppear {
            cameraManager.start()
        }
    }
}
