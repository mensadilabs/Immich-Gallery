//
//  AuthenticationService.swift
//  Immich Gallery
//
//  Created by mensadi-labs on 2025-06-29.
//

import Foundation

/// Service responsible for authentication and user management
class AuthenticationService: ObservableObject {
    @Published var isAuthenticated = false
    @Published var currentUser: Owner?
    
    private let networkService: NetworkService
    private let userManager: UserManager
    
    // Public access to network service properties
    var baseURL: String {
        return networkService.baseURL
    }
    
    var accessToken: String? {
        return networkService.accessToken
    }

    /// The authenticated API client shared by app features that need services
    /// beyond authentication itself.
    var authenticatedNetworkService: NetworkService {
        networkService
    }
    
    /// Returns the appropriate authentication headers based on current user's auth type
    func getAuthHeaders() -> [String: String] {
        guard let accessToken = networkService.accessToken else {
            return [:]
        }
        
        // Check current user's auth type through userManager
        let isApiKey = userManager.currentUser?.authType == .apiKey
        
        if isApiKey {
            return ["x-api-key": accessToken]
        } else {
            return ["Authorization": "Bearer \(accessToken)"]
        }
    }
    
    init(networkService: NetworkService, userManager: UserManager) {
        self.networkService = networkService
        self.userManager = userManager
        self.isAuthenticated = userManager.hasCurrentUser
        print("AuthenticationService: Initialized with isAuthenticated: \(isAuthenticated), hasCurrentUser: \(userManager.hasCurrentUser)")
        
        // Update network service with current user credentials if available
        networkService.updateCredentialsFromCurrentUser()
        
        validateTokenIfNeeded()
    }
    
    // MARK: - Authentication
    func signIn(serverURL: String, email: String, password: String, completion: @escaping (Bool, String?) -> Void) {
        Task {
            do {
                let token = try await userManager.authenticateWithCredentials(
                    serverURL: serverURL,
                    email: email,
                    password: password
                )
                
                // Update network service with current user credentials
                networkService.updateCredentialsFromCurrentUser()
                
                await MainActor.run {
                    self.isAuthenticated = true
                    print("AuthenticationService: Successfully authenticated user: \(email)")
                }
                
                // Fetch user details
                do {
                    try await self.fetchUserInfo()
                } catch {
                    // Create fallback user object from saved user
                    if let savedUser = userManager.findUser(email: email, serverURL: serverURL) {
                        await MainActor.run {
                            self.currentUser = Owner(
                                id: savedUser.id,
                                email: savedUser.email,
                                name: savedUser.name,
                                profileImagePath: "",
                                profileChangedAt: "",
                                avatarColor: "primary"
                            )
                        }
                    }
                }
                
                await MainActor.run {
                    completion(true, nil)
                }
                
            } catch {
                await MainActor.run {
                    completion(false, error.localizedDescription)
                }
            }
        }
    }
    
    func signInWithApiKey(serverURL: String, email: String, apiKey: String, completion: @escaping (Bool, String?) -> Void) {
        Task {
            do {
                let token = try await userManager.authenticateWithApiKey(
                    serverURL: serverURL,
                    email: email,
                    apiKey: apiKey
                )
                
                // Update network service with current user credentials
                networkService.updateCredentialsFromCurrentUser()
                
                await MainActor.run {
                    self.isAuthenticated = true
                    print("AuthenticationService: Successfully authenticated user with API key: \(email)")
                }
                
                // Fetch user details
                do {
                    try await self.fetchUserInfo()
                } catch {
                    // Create fallback user object from saved user
                    if let savedUser = userManager.findUser(email: email, serverURL: serverURL) {
                        await MainActor.run {
                            self.currentUser = Owner(
                                id: savedUser.id,
                                email: savedUser.email,
                                name: savedUser.name,
                                profileImagePath: "",
                                profileChangedAt: "",
                                avatarColor: "primary"
                            )
                        }
                    }
                }
                
                await MainActor.run {
                    completion(true, nil)
                }
                
            } catch {
                await MainActor.run {
                    completion(false, error.localizedDescription)
                }
            }
        }
    }
    
    /// Internal sign out method - logs out current user and switches to next available user if any exist
    /// For UI-initiated logout, use UserManager.logoutCurrentUser() directly
    func signOut() {
        print("AuthenticationService: Signing out user")
        
        Task {
            do {
                // Logout current user from UserManager (this will switch to another user if available)
                try await userManager.logoutCurrentUser()
                
                // Check if we still have a current user after logout
                if userManager.hasCurrentUser {
                    // Switch to the new current user
                    print("AuthenticationService: Switching to next available user after logout")
                    networkService.updateCredentialsFromCurrentUser()
                    
                    await MainActor.run {
                        self.isAuthenticated = true
                    }
                    
                    // Fetch the new current user info
                    try await fetchUserInfo()
                } else {
                    // No users left, fully sign out
                    print("AuthenticationService: No users left, fully signing out")
                    networkService.clearCredentials()
                    
                    await MainActor.run {
                        self.isAuthenticated = false
                        self.currentUser = nil
                    }
                }
                
                print("AuthenticationService: Successfully completed signout process")
            } catch {
                print("AuthenticationService: Error during signout: \(error)")
                
                // Even if logout fails, still clear the auth state
                networkService.clearCredentials()
                await MainActor.run {
                    self.isAuthenticated = false
                    self.currentUser = nil
                }
            }
        }
    }
    
    /// Remove all saved accounts before returning to the sign-in screen.
    @MainActor
    func signOutAllUsers() async throws {
        try await userManager.clearAllUsers()
        networkService.clearCredentials()
        currentUser = nil
        isAuthenticated = false
    }

    func switchUser(_ user: SavedUser) async throws {
        let token = try await userManager.switchToUser(user)
        
        // Update network service with current user credentials
        networkService.updateCredentialsFromCurrentUser()
        
        await MainActor.run {
            self.isAuthenticated = true
            print("AuthenticationService: Switched to user \(user.email)")
        }
        
        // Fetch user details from server
        do {
            try await fetchUserInfo()
        } catch {
            // Create fallback user object from saved user
            await MainActor.run {
                self.currentUser = Owner(
                    id: user.id,
                    email: user.email,
                    name: user.name,
                    profileImagePath: "",
                    profileChangedAt: "",
                    avatarColor: "primary"
                )
            }
        }
    }

    func unlockAuthSession(password: String? = nil, pinCode: String? = nil) async throws {
        let trimmedPassword = password?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPinCode = pinCode?.trimmingCharacters(in: .whitespacesAndNewlines)

        guard
            let credentialBody = makeUnlockRequestBody(password: trimmedPassword, pinCode: trimmedPinCode)
        else {
            throw UnlockError.missingCredentials
        }

        try await networkService.makeVoidRequest(
            endpoint: "/api/auth/session/unlock",
            method: .POST,
            body: credentialBody
        )
    }

    func lockAuthSession() async throws {
        try await networkService.makeVoidRequest(
            endpoint: "/api/auth/session/lock",
            method: .POST
        )
    }

    
    // MARK: - User Management
    
    /// Updates network credentials from current user
    func updateCredentialsFromCurrentUser() {
        networkService.updateCredentialsFromCurrentUser()
    }
    
    /// Clears network credentials
    func clearCredentials() {
        networkService.clearCredentials()
    }
    
    func fetchUserInfo() async throws {
        print("AuthenticationService: Fetching user info from server")
        let user: User = try await networkService.makeRequest(
            endpoint: "/api/users/me",
            responseType: User.self
        )
        
        let owner = Owner(
            id: user.id,
            email: user.email,
            name: user.name,
            profileImagePath: user.profileImagePath,
            profileChangedAt: user.profileChangedAt,
            avatarColor: user.avatarColor
        )
        
        DispatchQueue.main.async {
            print("AuthenticationService: Updating currentUser to \(owner.email)")
            self.currentUser = owner
        }
    }
    
    private func validateTokenIfNeeded() {
        guard isAuthenticated && !networkService.baseURL.isEmpty else { 
            print("AuthenticationService: Skipping token validation - not authenticated or no baseURL")
            return 
        }
        
        Task {
            do {
                try await fetchUserInfo()
                print("AuthenticationService: Token validation successful")
            } catch let error as NetworkError {
                print("AuthenticationService: Token validation failed with NetworkError: \(error)")
                
                if error.shouldLogout {
                    print("AuthenticationService: Logging out user due to authentication error: \(error)")
                    DispatchQueue.main.async {
                        self.signOut()
                           Task {
            if let bundleID = Bundle.main.bundleIdentifier {
                print("removing all shared data")
                UserDefaults.standard.removePersistentDomain(forName: bundleID)
                UserDefaults.standard.removePersistentDomain(forName: AppConstants.appGroupIdentifier)
                UserDefaults.standard.synchronize()
            }
          }
                    }
                } else {
                    print("AuthenticationService: Preserving authentication state despite error: \(error)")
                    // For server/network errors, preserve authentication state
                    // The user will see error messages in the UI but won't be logged out
                }
            } catch {
                print("AuthenticationService: Token validation failed with unexpected error: \(error)")
                // Handle unexpected errors conservatively - don't logout
                // This preserves user authentication state for unknown error types
            }
        }
    }

    private func makeUnlockRequestBody(password: String?, pinCode: String?) -> [String: Any]? {
        var body: [String: Any] = [:]

        if let password, !password.isEmpty {
            body["password"] = password
        }

        if let pinCode, !pinCode.isEmpty {
            body["pinCode"] = pinCode
        }

        return body.isEmpty ? nil : body
    }
}

private enum UnlockError: LocalizedError {
    case missingCredentials

    var errorDescription: String? {
        "Enter your password or PIN code to unlock locked assets."
    }
}
