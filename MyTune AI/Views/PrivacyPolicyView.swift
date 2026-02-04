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
                        Text(L10n.Privacy.title)
                            .font(.system(size: 32, weight: .bold))
                            .foregroundColor(.white)
                        
                        Text(L10n.Privacy.effectiveDate)
                            .font(.system(size: 14, weight: .regular))
                            .foregroundColor(.gray)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    
                    // Content
                    VStack(alignment: .leading, spacing: 20) {
                        section(
                            title: L10n.Privacy.section1Title,
                            content: L10n.Privacy.section1Content
                        )
                        
                        section(
                            title: L10n.Privacy.section2Title,
                            content: L10n.Privacy.section2Content
                        )
                        
                        section(
                            title: L10n.Privacy.section3Title,
                            content: L10n.Privacy.section3Content
                        )
                        
                        section(
                            title: L10n.Privacy.section4Title,
                            content: L10n.Privacy.section4Content
                        )
                        
                        section(
                            title: L10n.Privacy.section5Title,
                            content: L10n.Privacy.section5Content
                        )
                        
                        section(
                            title: L10n.Privacy.section6Title,
                            content: L10n.Privacy.section6Content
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
                            Text(L10n.Common.openInBrowser)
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
