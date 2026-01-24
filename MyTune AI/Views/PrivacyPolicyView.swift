import SwiftUI

struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss
    
    // GitHub Pages URL
    private let webURL = URL(string: "https://dbshiwiejsjdjdjjdj121-sketch.github.io/hello-lyra-pages/privacy.html")!
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Header
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Privacy Policy")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundColor(.white)
                        
                        Text("Effective Date: January 22, 2026")
                            .font(.system(size: 14, weight: .regular))
                            .foregroundColor(.gray)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    
                    // Content
                    VStack(alignment: .leading, spacing: 20) {
                        section(
                            title: "1. Information We Collect",
                            content: """
                            • Voice Data: To provide our core service, we collect audio recordings of your voice confessions. This data is processed to generate personalized music.
                            
                            • Account Information: We collect information provided through Apple Sign-In or Google Sign-In, such as your name and email address.
                            
                            • Usage Data: We track the number of songs generated to manage your daily and lifetime quotas.
                            
                            • Device Information: We may collect basic diagnostic data to improve app performance.
                            """
                        )
                        
                        section(
                            title: "2. How We Use Your Information",
                            content: """
                            • To create personalized song lyrics and music via our AI partners.
                            
                            • To maintain Lyra's "memory" and provide emotional continuity in your interactions.
                            
                            • To manage your Pro subscriptions and enforce usage limits.
                            
                            • To provide technical support and respond to your inquiries.
                            """
                        )
                        
                        section(
                            title: "3. Data Sharing and Third Parties",
                            content: """
                            We use third-party AI services to process data:
                            
                            • Google Gemini: For audio analysis and lyric generation.
                            
                            • Mureka API: For music synthesis.
                            
                            We do not sell your personal data to third parties. Data shared with these partners is used strictly for generating your content.
                            """
                        )
                        
                        section(
                            title: "4. Data Retention and Deletion",
                            content: """
                            • Your recordings and generated songs are stored securely on Firebase.
                            
                            • You have the right to delete your account at any time via the "Delete Account" button in the App Settings. Upon deletion, all your personal data, voice recordings, and generated songs will be permanently wiped from our servers.
                            """
                        )
                        
                        section(
                            title: "5. Children's Privacy",
                            content: """
                            Hello Lyra is not intended for children under the age of 13. We do not knowingly collect data from children.
                            """
                        )
                        
                        section(
                            title: "6. Contact Us",
                            content: """
                            If you have any questions about this Privacy Policy, please contact us at:
                            
                            Email: yiwangyuai1987@gmail.com
                            """
                        )
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 40)
                }
            }
            .background(Color.black.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        openInBrowser()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "safari")
                            Text("Open in Browser")
                        }
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.blue)
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.white.opacity(0.7))
                    }
                }
            }
        }
    }
    
    private func section(title: String, content: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
            
            Text(content)
                .font(.system(size: 15, weight: .regular))
                .foregroundColor(.white.opacity(0.8))
                .lineSpacing(4)
        }
    }
    
    private func openInBrowser() {
        UIApplication.shared.open(webURL)
    }
}
