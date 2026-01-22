import Foundation
import SwiftUI

@Observable
class AuthViewModel {
    var isLoading = false
    var errorMessage: String?
    
    private let firebaseService = FirebaseService.shared
    
    var isAuthenticated: Bool {
        firebaseService.isAuthenticated
    }
    
    var currentUser: User? {
        firebaseService.currentUser
    }
    
    // MARK: - Sign In Methods
    
    func signInWithApple() async {
        isLoading = true
        errorMessage = nil
        
        do {
            try await firebaseService.signInWithApple()
        } catch {
            errorMessage = "Sign in failed. Please try again."
            print("Apple Sign In Error: \(error)")
        }
        
        isLoading = false
    }
    
    func signInWithGoogle() async {
        isLoading = true
        errorMessage = nil
        
        do {
            try await firebaseService.signInWithGoogle()
        } catch {
            errorMessage = "Sign in failed. Please try again."
            print("Google Sign In Error: \(error)")
        }
        
        isLoading = false
    }
    
    func signInAnonymously() async {
        isLoading = true
        errorMessage = nil
        
        do {
            try await firebaseService.signInAnonymously()
        } catch {
            errorMessage = "Sign in failed. Please try again."
            print("Anonymous Sign In Error: \(error)")
        }
        
        isLoading = false
    }
    
    func signOut() {
        do {
            try firebaseService.signOut()
        } catch {
            errorMessage = "Sign out failed. Please try again."
        }
    }
}
