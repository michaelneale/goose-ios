//
//  ChatInputView.swift
//  Goose
//
//  Shared input field component used by WelcomeView and ChatView
//

import SwiftUI
import PhotosUI

struct ChatInputView: View {
    @Binding var text: String
    @Environment(\.colorScheme) var colorScheme
    @FocusState.Binding var isFocused: Bool
    
    // Configuration
    var placeholder: String = "I want to..."
    var showPlusButton: Bool = false
    var isLoading: Bool = false
    var voiceManager: EnhancedVoiceManager? = nil
    var continuousVoiceManager: ContinuousVoiceManager? = nil
    var onSubmit: () -> Void
    var onStop: (() -> Void)? = nil
    
    // Image support
    @Binding var selectedImages: [UIImage]
    var onRemoveImage: ((Int) -> Void)? = nil
    
    // Trial mode banner
    var showTrialBanner: Bool = false
    var onTrialBannerTap: (() -> Void)? = nil
    
    // Track input field height
    @State private var inputHeight: CGFloat = 80
    
    // PhotosPicker state
    @State private var photoPickerItem: PhotosPickerItem? = nil
    
    var body: some View {
        ZStack(alignment: .bottom) {
            // Trial mode banner (behind the input)
            if showTrialBanner {
                VStack(spacing: 0) {
                    TrialModeBanner(onTap: {
                        onTrialBannerTap?()
                    })
                    
                    // Spacer to extend behind input
                    Spacer()
                        .frame(height: 80)
                }
                .frame(height: 180) // Fixed total height
                .background(
                    RoundedRectangle(cornerRadius: 32)
                        .fill(colorScheme == .dark ?
                              Color(red: 0.15, green: 0.15, blue: 0.18) :
                              Color(red: 0.96, green: 0.96, blue: 0.98))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 32)
                        .strokeBorder(
                            colorScheme == .dark ?
                            Color(red: 0.25, green: 0.25, blue: 0.28) :
                            Color(red: 0.88, green: 0.88, blue: 0.90),
                            lineWidth: 1
                        )
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            
            // Listening indicator banner (behind the input) - GROWS WITH INPUT
            // For transcribe mode (EnhancedVoiceManager)
            if let vm = voiceManager,
               vm.voiceMode != .normal && vm.state == .listening {
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        Image(systemName: "waveform")
                            .font(.system(size: 20))
                            .foregroundColor(.blue)
                            .symbolEffect(.variableColor.iterative.reversing)
                        
                        Text("Listening...")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.primary)
                        
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 12)
                    
                    // Spacer that matches the input field height
                    Spacer()
                        .frame(height: inputHeight)
                }
                .background(
                    RoundedRectangle(cornerRadius: 32)
                        .fill(colorScheme == .dark ?
                              Color(red: 0.15, green: 0.15, blue: 0.18) :
                              Color(red: 0.96, green: 0.96, blue: 0.98))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 32)
                        .strokeBorder(
                            colorScheme == .dark ?
                            Color(red: 0.25, green: 0.25, blue: 0.28) :
                            Color(red: 0.88, green: 0.88, blue: 0.90),
                            lineWidth: 1
                        )
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                .animation(.easeInOut(duration: 0.2), value: inputHeight)
            }
            
            // Continuous voice mode banner (ContinuousVoiceManager)
            if let cvm = continuousVoiceManager, cvm.isVoiceMode {
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        Image(systemName: cvm.state.icon)
                            .font(.system(size: 20))
                            .foregroundColor(cvm.state.color)
                            .symbolEffect(.variableColor.iterative.reversing, isActive: cvm.state == .listening)
                        
                        Text(cvm.state.rawValue)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.primary)
                        
                        Spacer()
                        
                        // Volume indicator
                        if cvm.state == .listening && cvm.currentVolume > 0.01 {
                            HStack(spacing: 2) {
                                ForEach(0..<5) { i in
                                    RoundedRectangle(cornerRadius: 1)
                                        .fill(cvm.currentVolume > Float(i) * 0.2 ? Color.green : Color.gray.opacity(0.3))
                                        .frame(width: 3, height: CGFloat(4 + i * 2))
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 12)
                    
                    // Spacer that matches the input field height
                    Spacer()
                        .frame(height: inputHeight)
                }
                .background(
                    RoundedRectangle(cornerRadius: 32)
                        .fill(colorScheme == .dark ?
                              Color(red: 0.15, green: 0.15, blue: 0.18) :
                              Color(red: 0.96, green: 0.96, blue: 0.98))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 32)
                        .strokeBorder(
                            cvm.state.color.opacity(0.3),
                            lineWidth: 1
                        )
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                .animation(.easeInOut(duration: 0.2), value: inputHeight)
            }
            

            VStack(spacing: 0) {

                VStack(alignment: .leading, spacing: 12) {
                    // Image preview row (if images are selected)
                    if !selectedImages.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Array(selectedImages.enumerated()), id: \.offset) { index, image in
                                    ZStack(alignment: .topTrailing) {
                                        Image(uiImage: image)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 60, height: 60)
                                            .clipShape(RoundedRectangle(cornerRadius: 8))
                                        
                                        // Remove button
                                        Button(action: {
                                            onRemoveImage?(index)
                                        }) {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.system(size: 20))
                                                .foregroundColor(.white)
                                                .background(Circle().fill(Color.black.opacity(0.6)))
                                        }
                                        .offset(x: 6, y: -6)
                                    }
                                }
                            }
                            .padding(.horizontal, 2)
                        }
                        .frame(height: 68)
                    }
                    
                    // Text field on top
                    TextField(placeholder, text: $text, axis: .vertical)
                        .font(.system(size: 16))
                        .foregroundColor(.primary)
                        .lineLimit(1...4)
                        .padding(.vertical, 8)
                        .focused($isFocused)
                        .onSubmit {
                            onSubmit()
                        }
                    
                    // Buttons row at bottom
                    HStack(spacing: 10) {
                        // Photo picker button (optional)
                        if showPlusButton {
                            PhotosPicker(selection: $photoPickerItem, matching: .images) {
                                Image(systemName: "plus")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.primary)
                                    .frame(width: 32, height: 32)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16)
                                            .inset(by: 0.5)
                                            .stroke(Color(UIColor.separator), lineWidth: 0.5)
                                    )
                            }
                            .buttonStyle(.plain)
                            .onChange(of: photoPickerItem) { newItem in
                                Task {
                                    if let newItem = newItem,
                                       let data = try? await newItem.loadTransferable(type: Data.self),
                                       let image = UIImage(data: data) {
                                        await MainActor.run {
                                            selectedImages.append(image)
                                            photoPickerItem = nil
                                        }
                                    }
                                }
                            }
                        }
                        
                        Spacer()
                        
                        HStack(spacing: 10) {
                            // Voice mode indicator text (if voice manager provided)
                            if let vm = voiceManager, vm.voiceMode != .normal {
                                Text("Transcribe")
                                    .font(.caption)
                                    .fontWeight(.medium)
                                    .foregroundColor(.blue)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(Color.blue.opacity(0.1))
                                    )
                            }
                            
                            // Continuous voice mode indicator
                            if let cvm = continuousVoiceManager, cvm.isVoiceMode {
                                Text("Continuous")
                                    .font(.caption)
                                    .fontWeight(.medium)
                                    .foregroundColor(.green)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(Color.green.opacity(0.1))
                                    )
                            }
                            
                            // Transcribe button (if voice manager provided)
                            if let vm = voiceManager {
                                Button(action: {
                                    // Toggle transcribe mode
                                    vm.cycleVoiceMode()
                                }) {
                                    Image(systemName: vm.voiceMode == .normal ? "waveform" : "keyboard")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(vm.voiceMode == .normal ? .primary : .blue)
                                        .frame(width: 32, height: 32)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16)
                                                .inset(by: 0.5)
                                                .stroke(vm.voiceMode == .normal ? Color(UIColor.separator) : Color.blue.opacity(0.5), lineWidth: 0.5)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                            
                            // Continuous conversation button (if continuous voice manager provided)
                            if let cvm = continuousVoiceManager {
                                Button(action: {
                                    cvm.toggleVoiceMode()
                                }) {
                                    Image(systemName: cvm.isVoiceMode ? "mic.and.signal.meter.fill" : "mic.and.signal.meter")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(cvm.isVoiceMode ? .green : .primary)
                                        .frame(width: 32, height: 32)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16)
                                                .inset(by: 0.5)
                                                .stroke(cvm.isVoiceMode ? Color.green.opacity(0.5) : Color(UIColor.separator), lineWidth: 0.5)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                            
                            // Send/Stop button
                            Button(action: {
                                if isLoading, let stopHandler = onStop {
                                    stopHandler()
                                } else if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !selectedImages.isEmpty {
                                    onSubmit()
                                }
                            }) {
                                Image(systemName: isLoading ? "stop.fill" : "arrow.up")
                                    .font(.system(size: 17, weight: .medium))
                                    .foregroundColor(
                                        isLoading ? .white : (colorScheme == .dark ? .black : .white)
                                    )
                                    .frame(width: 32, height: 32)
                                    .background(
                                        isLoading ? Color.red :
                                        (text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && selectedImages.isEmpty
                                            ? Color.gray.opacity(0.3)
                                            : (colorScheme == .dark ? Color.white : Color.black))
                                    )
                                    .cornerRadius(16)
                            }
                            .buttonStyle(.plain)
                            .disabled(!isLoading && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && selectedImages.isEmpty)
                        }
                    }
                }
                .padding(.top, 10)
                .padding(.bottom, 10)
                .padding(.leading, 14)
                .padding(.trailing, 10)
                .frame(maxWidth: .infinity)
                .background(
                    GeometryReader { geometry in
                        Color(UIColor.secondarySystemBackground)
                            .onAppear {
                                inputHeight = geometry.size.height
                            }
                            .onChange(of: geometry.size.height) { newHeight in
                                inputHeight = newHeight
                            }
                    }
                )
                .cornerRadius(32)
                .overlay(
                    RoundedRectangle(cornerRadius: 32)
                        .inset(by: 0.5)
                        .stroke(Color(UIColor.separator), lineWidth: 0.5)
                )
                .shadow(
                    color: Color.black.opacity(0.1),
                    radius: 12,
                    x: 0,
                    y: 0
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 0)
            }
            .zIndex(1) // Input on top
        }
    }
}

#Preview {
    struct PreviewWrapper: View {
        @State private var text = ""
        @State private var selectedImages: [UIImage] = []
        @FocusState private var isFocused: Bool
        
        var body: some View {
            VStack {
                Spacer()
                
                // With trial banner
                ChatInputView(
                    text: $text,
                    isFocused: $isFocused,
                    showPlusButton: true,
                    onSubmit: {
                        print("Submit tapped with \(selectedImages.count) images")
                    },
                    selectedImages: $selectedImages,
                    onRemoveImage: { index in
                        selectedImages.remove(at: index)
                    },
                    showTrialBanner: true,
                    onTrialBannerTap: {
                        print("Trial banner tapped")
                    }
                )
            }
        }
    }
    
    return PreviewWrapper()
}
