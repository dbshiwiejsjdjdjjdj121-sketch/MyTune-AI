import Foundation
import Network

/// 网络状态监控服务
@MainActor
@Observable
final class NetworkMonitor {
    static let shared = NetworkMonitor()
    
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "NetworkMonitor")
    
    /// 是否连接到网络
    private(set) var isConnected = false
    
    /// 网络连接类型（wifi, cellular, other）
    private(set) var connectionType: ConnectionType = .none
    
    enum ConnectionType {
        case wifi
        case cellular
        case ethernet
        case other
        case none
    }
    
    private init() {
        startMonitoring()
    }
    
    /// 开始监控网络状态
    private func startMonitoring() {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                guard let self = self else { return }
                
                let wasConnected = self.isConnected
                self.isConnected = path.status == .satisfied
                
                // 更新连接类型
                if path.usesInterfaceType(.wifi) {
                    self.connectionType = .wifi
                } else if path.usesInterfaceType(.cellular) {
                    self.connectionType = .cellular
                } else if path.usesInterfaceType(.wiredEthernet) {
                    self.connectionType = .ethernet
                } else if path.status == .satisfied {
                    self.connectionType = .other
                } else {
                    self.connectionType = .none
                }
                
                // 网络状态变化通知
                if wasConnected != self.isConnected {
                    if self.isConnected {
                        print("✅ 网络已连接")
                        NotificationCenter.default.post(name: NSNotification.Name("NetworkDidConnect"), object: nil)
                    } else {
                        print("⚠️ 网络已断开")
                        NotificationCenter.default.post(name: NSNotification.Name("NetworkDidDisconnect"), object: nil)
                    }
                }
            }
        }
        
        monitor.start(queue: queue)
    }
    
    deinit {
        monitor.cancel()
    }
}
