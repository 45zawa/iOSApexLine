import Foundation
import UIKit
import SwiftUI

// MARK: - KmlShareHelper

@MainActor
enum KmlShareHelper {
    private static let googleEarthSchemes = ["googleearth", "comgoogleearth"]

    /// 共有シート（UIActivityViewController）を表示してKMLファイルを共有する
    @discardableResult
    static func shareKmlFile(
        from presentingViewController: UIViewController? = nil,
        kmlFileURL: URL,
        completion: ((Bool) -> Void)? = nil
    ) -> Bool {
        guard FileManager.default.fileExists(atPath: kmlFileURL.path) else {
            completion?(false)
            return false
        }

        guard let topVC = presentingViewController ?? topViewController() else {
            completion?(false)
            return false
        }

        let fileName = kmlFileURL.lastPathComponent
        let shareMessage = "APEX LINE KMLファイル: \(fileName)"
        let activityItems: [Any] = [kmlFileURL, shareMessage]

        let controller = UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
        controller.setValue(fileName, forKey: "subject")

        if let popover = controller.popoverPresentationController {
            popover.sourceView = topVC.view
            popover.sourceRect = CGRect(
                x: topVC.view.bounds.midX,
                y: topVC.view.bounds.midY,
                width: 1,
                height: 1
            )
            popover.permittedArrowDirections = []
        }

        controller.completionWithItemsHandler = { _, completed, _, _ in
            completion?(completed)
        }

        topVC.present(controller, animated: true)
        return true
    }

    /// Google Earth アプリ（または対応URLスキーム）でKMLファイルを開く。
    /// Google Earth が開けない場合は共有シート（UIActivityViewController）へフォールバックする。
    @discardableResult
    static func openKmlInGoogleEarth(
        from presentingViewController: UIViewController? = nil,
        kmlFileURL: URL
    ) -> Bool {
        guard FileManager.default.fileExists(atPath: kmlFileURL.path) else {
            return false
        }

        let application = UIApplication.shared
        for scheme in googleEarthSchemes {
            if let url = URL(string: "\(scheme)://"), application.canOpenURL(url) {
                application.open(url, options: [:]) { opened in
                    if !opened {
                        _ = shareKmlFile(from: presentingViewController, kmlFileURL: kmlFileURL)
                    }
                }
                return true
            }
        }

        return shareKmlFile(from: presentingViewController, kmlFileURL: kmlFileURL)
    }

    /// SwiftUI View 側から KML ファイルを共有するための ShareLink ラッパー
    struct ShareLinkButton<Label: View>: View {
        let kmlFileURL: URL
        @ViewBuilder let label: () -> Label

        var body: some View {
            ShareLink(
                item: kmlFileURL,
                subject: Text(kmlFileURL.lastPathComponent),
                message: Text("APEX LINE KMLファイル: \(kmlFileURL.lastPathComponent)"),
                preview: SharePreview(kmlFileURL.lastPathComponent, icon: Image(systemName: "map"))
            ) {
                label()
            }
        }
    }

    // MARK: - Private Helpers

    private static func topViewController(base: UIViewController? = nil) -> UIViewController? {
        let root: UIViewController?
        if let base {
            root = base
        } else {
            let activeScene = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive }
                ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first

            let keyWindow = activeScene?.windows.first(where: { $0.isKeyWindow })
                ?? activeScene?.windows.first
            root = keyWindow?.rootViewController
        }

        if let nav = root as? UINavigationController {
            return topViewController(base: nav.visibleViewController)
        }
        if let tab = root as? UITabBarController {
            return topViewController(base: tab.selectedViewController)
        }
        if let presented = root?.presentedViewController {
            return topViewController(base: presented)
        }
        return root
    }
}
