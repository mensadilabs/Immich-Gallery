//
//  SignInView.swift
//  Immich Gallery
//
//  Created by mensadi-labs on 2025-06-29.
//

import SwiftUI

struct SignInView: View {
    @ObservedObject var authService: AuthenticationService
    @ObservedObject var userManager: UserManager
    let mode: Mode
    let onUserAdded: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var serverURL = "http://localhost:2283"
    @State private var email = ""
    @State private var password = ""
    @State private var apiKey = ""
    @State private var authType: AuthType = .password
    @State private var isLoading = false
    @State private var showError = false
    @State private var errorMessage = ""
    
    enum AuthType {
        case password
        case apiKey
    }
    
    enum Mode {
        case signIn
        case addUser
    }
    
    init(authService: AuthenticationService, userManager: UserManager, mode: Mode = .signIn, onUserAdded: (() -> Void)? = nil) {
        self.authService = authService
        self.userManager = userManager
        self.mode = mode
        self.onUserAdded = onUserAdded
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                SharedGradientBackground().ignoresSafeArea()

                HStack(spacing: 150) {
                    signInForm
                        .frame(width: 690)
                        .focusSection()

                    brandPanel
                        .frame(width: 720, height: 820)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 100)
                .padding(.vertical, 60)
            }
            .alert(mode == .addUser ? "Add User Error" : "Sign In Error", isPresented: $showError) {
                Button("OK") { }
            } message: {
                Text(errorMessage)
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var signInForm: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 10) {
                Text(mode == .addUser ? "Add an account" : "Immich Gallery")
                    .font(.largeTitle.bold())
                Text(mode == .addUser ? "Connect another Immich account." : "Sign in to your Immich server.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 8)

            Picker("Authentication Type", selection: $authType) {
                Text("Password").tag(AuthType.password)
                Text("API Key").tag(AuthType.apiKey)
            }
            .pickerStyle(.segmented)
            .disabled(isLoading)

            VStack(alignment: .leading, spacing: 10) {
                Text("Server URL").font(.headline)
                TextField("https://your-immich-server.com", text: $serverURL)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .keyboardType(.URL)
                    .accessibilityLabel("Server URL")
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Email").font(.headline)
                TextField("your-email@example.com", text: $email)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .keyboardType(.emailAddress)
                    .accessibilityLabel("Email")
            }

            VStack(alignment: .leading, spacing: 10) {
                Text(authType == .password ? "Password" : "API Key").font(.headline)
                if authType == .password {
                    SecureField("Enter your password", text: $password)
                        .accessibilityLabel("Password")
                } else {
                    SecureField("Enter your API key", text: $apiKey)
                        .accessibilityLabel("API Key")
                }
            }

            Button(action: signIn) {
                HStack(spacing: 14) {
                    if isLoading {
                        ProgressView().scaleEffect(0.8)
                    } else {
                        Image(systemName: mode == .addUser ? "plus.circle.fill" : "arrow.right.circle.fill")
                    }
                    Text(isLoading ? (mode == .addUser ? "Adding User…" : "Signing In…") : (mode == .addUser ? "Add User" : "Sign In"))
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isLoading || serverURL.isEmpty || email.isEmpty || (authType == .password ? password.isEmpty : apiKey.isEmpty))
            .padding(.top, 8)

            Text("Make sure your Immich server is accessible from this device.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var brandPanel: some View {
        VStack(spacing: 34) {
            Spacer(minLength: 0)
            Image("icon")
                .resizable()
                .scaledToFit()
                .frame(width: authType == .apiKey ? 260 : 420, height: authType == .apiKey ? 178.75 : 288.75)
                .clipShape(RoundedRectangle(cornerRadius: authType == .apiKey ? 24 : 38, style: .continuous))
                .shadow(color: .black.opacity(0.25), radius: 28, y: 16)
                .accessibilityHidden(true)

            if authType == .apiKey {
                permissionsPanel
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: authType)
    }

    private var permissionsPanel: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("API key permissions")
                .font(.title2.bold())

            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 15) {
                ForEach(Self.apiKeyPermissions, id: \.self) { permission in
                    Label(permission, systemImage: "checkmark.circle.fill")
                        .font(.system(size: 25, weight: .medium, design: .monospaced))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
        }
        .padding(30)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 24))
    }

    private static let apiKeyPermissions = [
        "album.read", "asset.download", "asset.read", "asset.statistics", "asset.view",
        "folder.read", "person.read", "stack.read", "tag.read", "user.read", "userProfileImage.read"
    ]
    
    private func signIn() {
        guard !serverURL.isEmpty && !email.isEmpty && (authType == .password ? !password.isEmpty : !apiKey.isEmpty) else {
            return
        }
        
        isLoading = true
        
        // Clean up the server URL
        var cleanURL = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanURL.hasPrefix("http://") && !cleanURL.hasPrefix("https://") {
            cleanURL = "https://" + cleanURL
        }
        
        // Remove trailing slash if present
        if cleanURL.hasSuffix("/") {
            cleanURL = String(cleanURL.dropLast())
        }
        
        // Validate URL format
        guard URL(string: cleanURL) != nil else {
            isLoading = false
            showError = true
            errorMessage = "Please enter a valid server URL"
            return
        }
        
        Task {
            do {
                if mode == .addUser {
                    // Add user mode: authenticate, save user, and switch to them
                    if authType == .password {
                        _ = try await userManager.authenticateWithCredentials(
                            serverURL: cleanURL,
                            email: email,
                            password: password
                        )
                    } else {
                        _ = try await userManager.authenticateWithApiKey(
                            serverURL: cleanURL,
                            email: email,
                            apiKey: apiKey
                        )
                    }
                    
                    // Find the newly added user
                    let newUser = userManager.findUser(email: email, serverURL: cleanURL)
                    
                    // Switch to the new user
                    if let newUser = newUser {
                        try await authService.switchUser(newUser)
                        
                        // Refresh the app after switching users
                        await MainActor.run {
                            NotificationCenter.default.post(name: NSNotification.Name(NotificationNames.refreshAllTabs), object: nil)
                        }
                    }
                    
                    await MainActor.run {
                        onUserAdded?()
                        dismiss()
                        isLoading = false
                    }
                } else {
                    // Regular sign in mode: use the existing auth service
                    if authType == .password {
                        authService.signIn(serverURL: cleanURL, email: email, password: password) { success, error in
                            DispatchQueue.main.async {
                                isLoading = false
                                
                                if !success {
                                    showError = true
                                    errorMessage = error ?? "Failed to sign in. Please check your credentials and try again."
                                }
                            }
                        }
                    } else {
                        authService.signInWithApiKey(serverURL: cleanURL, email: email, apiKey: apiKey) { success, error in
                            DispatchQueue.main.async {
                                isLoading = false
                                
                                if !success {
                                    showError = true
                                    errorMessage = error ?? "Failed to sign in. Please check your API key and try again."
                                }
                            }
                        }
                    }
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                    showError = true
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
    
}

#Preview {
    let userManager = UserManager()
    let networkService = NetworkService(userManager: userManager)
    let authService = AuthenticationService(networkService: networkService, userManager: userManager)
    SignInView(authService: authService, userManager: userManager, mode: .signIn)
}

