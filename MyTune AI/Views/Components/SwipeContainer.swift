import SwiftUI

/// 轻量化自定义侧滑容器
/// 提供悬浮圆形按钮的侧滑菜单效果
struct SwipeContainer<Content: View>: View {
    let content: Content
    let onDelete: () -> Void
    let onShare: () -> Void
    
    @Binding var activeSwipeId: String?
    let itemId: String
    
    @State private var dragOffset: CGFloat = 0
    @State private var isSwiped: Bool = false
    @State private var hapticFeedback = UIImpactFeedbackGenerator(style: .light)
    
    private let maxSwipeDistance: CGFloat = -140
    private let triggerThreshold: CGFloat = -70
    private let buttonSize: CGFloat = 56
    private let buttonSpacing: CGFloat = 12
    
    init(
        itemId: String,
        activeSwipeId: Binding<String?>,
        onDelete: @escaping () -> Void,
        onShare: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.itemId = itemId
        self._activeSwipeId = activeSwipeId
        self.onDelete = onDelete
        self.onShare = onShare
        self.content = content()
    }
    
    var body: some View {
        ZStack(alignment: .trailing) {
            // 背景层：悬浮按钮
            HStack(spacing: buttonSpacing) {
                // Share 按钮（蓝色）
                Button(action: {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                        resetSwipe()
                    }
                    onShare()
                }) {
                    Image(systemName: "square.and.arrow.up.fill")
                        .font(.title3)
                        .foregroundColor(.white)
                        .frame(width: buttonSize, height: buttonSize)
                        .background(
                            ZStack {
                                Circle()
                                    .fill(.ultraThinMaterial)
                                Circle()
                                    .fill(Color.blue.opacity(0.3))
                            }
                        )
                        .clipShape(Circle())
                        .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                }
                
                // Delete 按钮（红色）
                Button(action: {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                        resetSwipe()
                    }
                    onDelete()
                }) {
                    Image(systemName: "trash.fill")
                        .font(.title3)
                        .foregroundColor(.white)
                        .frame(width: buttonSize, height: buttonSize)
                        .background(
                            ZStack {
                                Circle()
                                    .fill(.ultraThinMaterial)
                                Circle()
                                    .fill(Color.red.opacity(0.3))
                            }
                        )
                        .clipShape(Circle())
                        .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                }
            }
            .padding(.trailing, 16)
            // ✅ 核心修复：根据 dragOffset 渐进显示，而不是只根据 isSwiped
            .opacity(dragOffset < -20 ? min(1.0, abs(dragOffset) / abs(maxSwipeDistance)) : 0)
            
            // 前景层：卡片内容
            content
                .offset(x: dragOffset)
                .scaleEffect(isSwiped ? 0.98 : 1.0)
                // ✅ 核心修复：使用 highPriorityGesture，并加入严格的方向过滤
                .highPriorityGesture(
                    DragGesture(minimumDistance: 15)
                        .onChanged { value in
                            let horizontalMovement = abs(value.translation.width)
                            let verticalMovement = abs(value.translation.height)
                            
                            // ✅ 核心修复：如果垂直位移大于水平位移，立即放弃手势，让给 ScrollView
                            guard horizontalMovement > verticalMovement else {
                                return
                            }
                            
                            // 如果其他卡片已经打开，先关闭它
                            if activeSwipeId != nil && activeSwipeId != itemId {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    activeSwipeId = nil
                                }
                            }
                            
                            // 限制只能向左滑动
                            let newOffset = min(0, max(value.translation.width, maxSwipeDistance))
                            dragOffset = newOffset
                            
                            // 实时更新状态，配合 opacity 产生渐现效果
                            if newOffset < triggerThreshold {
                                if !isSwiped {
                                    hapticFeedback.impactOccurred()
                                    isSwiped = true
                                    activeSwipeId = itemId
                                }
                            } else {
                                if isSwiped {
                                    isSwiped = false
                                    if activeSwipeId == itemId {
                                        activeSwipeId = nil
                                    }
                                }
                            }
                        }
                        .onEnded { value in
                            let horizontalMovement = abs(value.translation.width)
                            let verticalMovement = abs(value.translation.height)
                            
                            // 只在水平滑动时处理
                            guard horizontalMovement > verticalMovement else {
                                // 如果是垂直滑动，重置
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    resetSwipe()
                                }
                                return
                            }
                            
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                if value.translation.width < triggerThreshold {
                                    // 保持展开
                                    dragOffset = maxSwipeDistance
                                    isSwiped = true
                                    activeSwipeId = itemId
                                    hapticFeedback.impactOccurred()
                                } else {
                                    // 回弹
                                    resetSwipe()
                                }
                            }
                        }
                )
        }
        .contentShape(Rectangle())
        .onChange(of: activeSwipeId) { oldValue, newValue in
            // 如果当前卡片不是激活的，自动关闭
            if newValue != itemId && isSwiped {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    resetSwipe()
                }
            }
        }
    }
    
    private func resetSwipe() {
        dragOffset = 0
        isSwiped = false
        if activeSwipeId == itemId {
            activeSwipeId = nil
        }
    }
}
