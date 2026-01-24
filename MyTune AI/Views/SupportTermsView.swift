import SwiftUI

struct SupportTermsView: View {
    @Environment(\.dismiss) private var dismiss
    
    // GitHub Pages URL
    private let webURL = URL(string: "https://dbshiwiejsjdjdjjdj121-sketch.github.io/hello-lyra-pages/terms.html")!
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Header
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Terms of Service & Support")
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
                            title: "1. Description of Service",
                            content: """
                            Hello Lyra is an AI-powered emotional companion that creates original music based on user voice input. The service utilizes generative AI technology (Gemini and Mureka).
                            """
                        )
                        
                        section(
                            title: "2. Subscriptions and Payments",
                            content: """
                            • Tiers: We offer Weekly ($4.99), Monthly ($9.99), and Yearly ($79.99) subscription plans.
                            
                            • Billing: All payments are processed through the Apple App Store. Subscriptions automatically renew unless canceled at least 24 hours before the end of the current period.
                            
                            • Refunds: Refund requests must be directed to Apple Support.
                            """
                        )
                        
                        section(
                            title: "3. Usage Limits",
                            content: """
                            • Free users are entitled to 5 lifetime song generations.
                            
                            • Pro users are limited to 5 song generations per day to ensure service stability and quality.
                            """
                        )
                        
                        section(
                            title: "4. Content Ownership",
                            content: """
                            Users retain the rights to the voice input provided. The music generated is for personal, non-commercial use unless otherwise stated in specific Pro licensing terms.
                            """
                        )
                        
                        section(
                            title: "5. Technical Support",
                            content: """
                            If you experience any issues with:
                            
                            • Song generation or playback
                            • Subscription status
                            • App crashes or bugs
                            
                            Please reach out to our support team. We aim to respond to all inquiries within 48 hours.
                            
                            Support Contact:
                            Email: yiwangyuai1987@gmail.com
                            """
                        )
                        
                        section(
                            title: "6. Disclaimer",
                            content: """
                            AI technology can be unpredictable. Hello Lyra does not guarantee that every generated song will meet artistic expectations or be free of technical artifacts.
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
