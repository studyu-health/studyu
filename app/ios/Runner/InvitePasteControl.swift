import Flutter
import UIKit
import UniformTypeIdentifiers

/// Shows the system paste button. iOS lets it read the clipboard without a prompt.
final class InvitePasteControlFactory: NSObject, FlutterPlatformViewFactory {
  static let viewType = "studyu/invite_paste_control"

  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    let channel = FlutterMethodChannel(
      name: "\(Self.viewType)_\(viewId)",
      binaryMessenger: messenger
    )
    return InvitePasteControl(
      frame: frame,
      arguments: args as? [String: Any] ?? [:],
      onPaste: { channel.invokeMethod("paste", arguments: $0) }
    )
  }
}

private final class InvitePasteControl: NSObject, FlutterPlatformView {
  private let target: PasteTarget

  init(frame: CGRect, arguments: [String: Any], onPaste: @escaping (String?) -> Void) {
    target = PasteTarget(frame: frame, onPaste: onPaste)
    super.init()

    let background = (arguments["backgroundColor"] as? Int).map(UIColor.init(argb:))
    let foreground = (arguments["foregroundColor"] as? Int).map(UIColor.init(argb:))
    let control: UIControl
    if #available(iOS 16.0, *) {
      let configuration = UIPasteControl.Configuration()
      configuration.displayMode = .iconAndLabel
      configuration.cornerStyle = .capsule
      configuration.baseBackgroundColor = background
      configuration.baseForegroundColor = foreground
      let pasteControl = UIPasteControl(configuration: configuration)
      pasteControl.target = target
      pasteControl.accessibilityLabel = arguments["label"] as? String
      control = pasteControl
    } else {
      // iOS 15 reads the clipboard without a prompt, so a plain button is enough.
      var configuration = UIButton.Configuration.filled()
      configuration.image = UIImage(systemName: "doc.on.clipboard")
      configuration.title = arguments["label"] as? String
      configuration.cornerStyle = .capsule
      configuration.baseBackgroundColor = background
      configuration.baseForegroundColor = foreground
      let button = UIButton(configuration: configuration)
      button.accessibilityLabel = arguments["label"] as? String
      button.addAction(
        UIAction { _ in onPaste(UIPasteboard.general.string) },
        for: .touchUpInside
      )
      control = button
    }
    // The system paste button draws nothing when its content does not fit the frame.
    control.maximumContentSizeCategory = .extraExtraExtraLarge
    // Leading-aligned at its natural width, like the Material TextButton on Android and web.
    control.translatesAutoresizingMaskIntoConstraints = false
    target.addSubview(control)
    NSLayoutConstraint.activate([
      control.leadingAnchor.constraint(equalTo: target.leadingAnchor),
      control.trailingAnchor.constraint(lessThanOrEqualTo: target.trailingAnchor),
      control.topAnchor.constraint(equalTo: target.topAnchor),
      control.bottomAnchor.constraint(equalTo: target.bottomAnchor),
    ])
  }

  func view() -> UIView { target }
}

/// Receives the items from the system paste button.
private final class PasteTarget: UIView {
  private let onPaste: (String?) -> Void

  init(frame: CGRect, onPaste: @escaping (String?) -> Void) {
    self.onPaste = onPaste
    super.init(frame: frame)
    pasteConfiguration = UIPasteConfiguration(
      acceptableTypeIdentifiers: [UTType.url.identifier, UTType.plainText.identifier]
    )
  }

  required init?(coder: NSCoder) { nil }

  override func paste(itemProviders: [NSItemProvider]) {
    guard let provider = itemProviders.first else { return onPaste(nil) }
    let deliver: (String?) -> Void = { text in
      DispatchQueue.main.async { self.onPaste(text) }
    }
    if provider.canLoadObject(ofClass: URL.self) {
      _ = provider.loadObject(ofClass: URL.self) { url, _ in deliver(url?.absoluteString) }
    } else if provider.canLoadObject(ofClass: String.self) {
      _ = provider.loadObject(ofClass: String.self) { text, _ in deliver(text) }
    } else {
      onPaste(nil)
    }
  }
}

private extension UIColor {
  convenience init(argb: Int) {
    self.init(
      red: CGFloat((argb >> 16) & 0xFF) / 255,
      green: CGFloat((argb >> 8) & 0xFF) / 255,
      blue: CGFloat(argb & 0xFF) / 255,
      alpha: CGFloat((argb >> 24) & 0xFF) / 255
    )
  }
}
