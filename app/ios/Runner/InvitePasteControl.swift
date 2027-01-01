import Flutter
import UIKit
import UniformTypeIdentifiers

/// Checks clipboard content metadata without reading text or triggering the iOS paste prompt.
final class InviteClipboardHintChannel {
  static let channelName = "studyu/invite_clipboard_hint"

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "detectHint" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let pasteboard = UIPasteboard.general
      guard pasteboard.hasStrings else {
        result("empty")
        return
      }
      if #available(iOS 14.0, *) {
        pasteboard.detectPatterns(for: [.probableWebURL]) { detection in
          DispatchQueue.main.async {
            if case .success(let patterns) = detection, patterns.contains(.probableWebURL) {
              result("url")
            } else {
              result("text")
            }
          }
        }
      } else {
        result("text")
      }
    }
  }
}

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
      channel: channel
    )
  }
}

private final class InvitePasteControl: NSObject, FlutterPlatformView {
  private let target: PasteTarget
  private let control: UIControl
  private let channel: FlutterMethodChannel

  init(frame: CGRect, arguments: [String: Any], channel: FlutterMethodChannel) {
    self.channel = channel
    target = PasteTarget(
      frame: frame,
      onPaste: { channel.invokeMethod("paste", arguments: $0) },
      onSizeChanged: { size in
        channel.invokeMethod(
          "sizeChanged",
          arguments: ["width": Double(size.width), "height": Double(size.height)]
        )
      }
    )

    let background = (arguments["backgroundColor"] as? Int).map(UIColor.init(argb:))
    let foreground = (arguments["foregroundColor"] as? Int).map(UIColor.init(argb:))
    let initialEnabled = arguments["enabled"] as? Bool ?? true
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
        UIAction { _ in channel.invokeMethod("paste", arguments: UIPasteboard.general.string) },
        for: .touchUpInside
      )
      control = button
    }

    super.init()

    // The system paste button draws nothing when its content does not fit the frame.
    control.maximumContentSizeCategory = .extraExtraExtraLarge
    control.translatesAutoresizingMaskIntoConstraints = false
    target.attach(control: control)
    target.addSubview(control)
    NSLayoutConstraint.activate([
      control.leadingAnchor.constraint(equalTo: target.leadingAnchor),
      control.trailingAnchor.constraint(equalTo: target.trailingAnchor),
      control.topAnchor.constraint(equalTo: target.topAnchor),
      control.bottomAnchor.constraint(equalTo: target.bottomAnchor),
    ])

    applyEnabled(initialEnabled)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      if call.method == "setEnabled" {
        let enabled = call.arguments as? Bool ?? true
        self.applyEnabled(enabled)
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    DispatchQueue.main.async { [weak self] in
      self?.target.reportPreferredSize()
    }
  }

  private func applyEnabled(_ enabled: Bool) {
    control.isEnabled = enabled
    control.isUserInteractionEnabled = enabled
    control.alpha = enabled ? 1.0 : 0.38
  }

  func view() -> UIView { target }
}

/// Receives the items from the system paste button and reports its fitted size.
private final class PasteTarget: UIView {
  private let onPaste: (String?) -> Void
  private let onSizeChanged: (CGSize) -> Void
  private weak var measuredControl: UIControl?
  private var lastReportedSize: CGSize = .zero

  init(
    frame: CGRect,
    onPaste: @escaping (String?) -> Void,
    onSizeChanged: @escaping (CGSize) -> Void
  ) {
    self.onPaste = onPaste
    self.onSizeChanged = onSizeChanged
    super.init(frame: frame)
    pasteConfiguration = UIPasteConfiguration(
      acceptableTypeIdentifiers: [UTType.url.identifier, UTType.plainText.identifier]
    )
  }

  required init?(coder: NSCoder) { nil }

  func attach(control: UIControl) {
    measuredControl = control
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    reportPreferredSize()
  }

  override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
    super.traitCollectionDidChange(previousTraitCollection)
    if previousTraitCollection?.preferredContentSizeCategory
      != traitCollection.preferredContentSizeCategory
    {
      reportPreferredSize()
    }
  }

  func reportPreferredSize() {
    guard let control = measuredControl else { return }
    let unbounded = CGSize(
      width: CGFloat.greatestFiniteMagnitude,
      height: CGFloat.greatestFiniteMagnitude
    )
    var measured = control.sizeThatFits(unbounded)
    if measured.width <= 0 || measured.height <= 0 {
      measured = control.intrinsicContentSize
    }
    if measured.width <= 0 || measured.height <= 0 {
      measured = control.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
    }
    guard measured.width > 0, measured.height > 0 else { return }

    // Extra padding keeps out-of-process UIPasteControl text unclipped at XXXL.
    let targetSize = CGSize(
      width: max(ceil(measured.width) + 6, 112),
      height: max(ceil(measured.height) + 4, 48)
    )
    if abs(targetSize.width - lastReportedSize.width) >= 0.5
      || abs(targetSize.height - lastReportedSize.height) >= 0.5
    {
      lastReportedSize = targetSize
      onSizeChanged(targetSize)
    }
  }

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
