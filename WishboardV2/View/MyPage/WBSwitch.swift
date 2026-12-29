//
//  WBSwitch.swift
//  WishboardV2
//

import UIKit
import Then
import Core

/// 위시보드 전용 토글.
///
/// `UISwitch` 를 안 쓰는 이유가 있습니다. 애플 스위치는 **51x31 에 고정**이고 손잡이
/// 크기도 못 바꿉니다. 목업은 52x26 에 손잡이 20 이라 비율이 아예 달라서, 전에는
/// `CGAffineTransform(scaleX: 0.8, y: 0.75)` 로 가로세로를 다르게 눌러 맞췄습니다.
/// 그러면 손잡이 원이 타원이 되고, `cornerRadius` 가 변형 전 크기로 잡혀 꺼짐 상태
/// 모서리도 어긋납니다. 그래서 직접 그립니다.
final class WBSwitch: UIControl {

    // MARK: - 크기 (목업 실측)

    /// 트랙 크기. 모서리는 높이의 절반이라 알약이 됩니다.
    ///
    /// 목업은 화면 폭의 10.7% 이고, 전에 쓰던 52 는 13.2% 라 눈에 띄게 컸습니다.
    /// 목업 실측값은 42×21 인데, 21 로 두면 손잡이 여백이 2.5 가 되어 반픽셀이
    /// 생깁니다. 1 만 키워 **전부 정수로** 떨어지게 했습니다. 육안 차이는 없습니다.
    private static let trackSize = CGSize(width: 42, height: 22)
    /// 손잡이 지름. 트랙 높이에서 위아래 여백 3 씩을 뺀 값입니다.
    private static let knobDiameter: CGFloat = 16
    /// 손잡이와 트랙 사이 여백. 위아래 좌우 모두 같습니다.
    private static let knobInset: CGFloat = (trackSize.height - knobDiameter) / 2
    /// 손잡이가 왼쪽 끝에서 오른쪽 끝까지 가는 거리.
    private static let travel = trackSize.width - knobDiameter - knobInset * 2
    /// 누르고 있는 동안 손잡이가 이만큼 옆으로 늘어납니다. 애플 스위치와 같은 느낌입니다.
    private static let pressedStretch: CGFloat = 4
    /// 이만큼 넘게 움직여야 끌기로 봅니다. 손가락이 조금 흔들린 건 탭입니다.
    private static let dragSlop: CGFloat = 2

    private static let onColor: UIColor = .green_500
    private static let offColor: UIColor = .gray_300

    // MARK: - 상태

    private var storedIsOn = false

    /// 지금 켜져 있는지. 코드로 넣을 때는 애니메이션 없이 바로 반영합니다.
    ///
    /// 목록을 다시 그릴 때 토글이 혼자 스르륵 움직이면 어색하기 때문입니다.
    /// 손으로 바꿀 때는 `setOn(_:animated:)` 을 씁니다.
    var isOn: Bool {
        get { storedIsOn }
        set { setOn(newValue, animated: false) }
    }

    /// 손가락이 닿아 있거나 애니메이션이 도는 동안 참입니다.
    ///
    /// 이때 `layoutSubviews` 가 손잡이 자리를 다시 잡으면 움직이던 게 뚝 끊깁니다.
    /// 셀이 다시 배치될 때 그 일이 실제로 일어나서, 그동안은 건드리지 않습니다.
    private var isInteracting = false

    private var dragStartX: CGFloat = 0
    private var knobStartX: CGFloat = 0
    private var didDrag = false

    // MARK: - 뷰

    private let track = UIView().then {
        $0.layer.cornerRadius = WBSwitch.trackSize.height / 2
        $0.isUserInteractionEnabled = false
    }

    private let knob = UIView().then {
        $0.backgroundColor = .white
        $0.layer.cornerRadius = WBSwitch.knobDiameter / 2
        $0.isUserInteractionEnabled = false
        // 흰 손잡이가 연한 초록 위에서 묻히지 않게 아주 옅은 그림자를 둡니다.
        $0.layer.shadowColor = UIColor.black.cgColor
        $0.layer.shadowOpacity = 0.12
        $0.layer.shadowRadius = 2
        $0.layer.shadowOffset = CGSize(width: 0, height: 1)
    }

    // MARK: - Life Cycle

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }

    private func setupView() {
        addSubview(track)
        addSubview(knob)

        isAccessibilityElement = true
        accessibilityTraits = .button

        place()
        updateAccessibility()
    }

    override var intrinsicContentSize: CGSize { Self.trackSize }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !isInteracting else { return }
        place()
    }

    // MARK: - 그리기

    /// 손잡이가 끝에 붙어 있을 때의 x.
    private func knobX(on: Bool) -> CGFloat {
        on ? Self.knobInset + Self.travel : Self.knobInset
    }

    /// 지금 상태대로 트랙과 손잡이를 제자리에 놓습니다. 손잡이 폭도 원래대로 돌립니다.
    private func place() {
        track.frame = CGRect(origin: .zero, size: Self.trackSize)
        track.backgroundColor = storedIsOn ? Self.onColor : Self.offColor
        knob.frame = CGRect(x: knobX(on: storedIsOn),
                            y: Self.knobInset,
                            width: Self.knobDiameter,
                            height: Self.knobDiameter)
    }

    /// 켜고 끕니다. 손으로 바꿀 때만 애니메이션을 줍니다.
    func setOn(_ on: Bool, animated: Bool) {
        guard storedIsOn != on else { return }
        storedIsOn = on
        updateAccessibility()
        animateToState(animated: animated)
    }

    private func animateToState(animated: Bool) {
        guard animated, !UIAccessibility.isReduceMotionEnabled else {
            isInteracting = false
            place()
            return
        }

        isInteracting = true
        // 끝에서 살짝 넘겼다 붙는 느낌입니다. 애플 스위치와 비슷한 탄성입니다.
        UIView.animate(withDuration: 0.25,
                       delay: 0,
                       usingSpringWithDamping: 0.8,
                       initialSpringVelocity: 0.4,
                       options: [.beginFromCurrentState, .allowUserInteraction],
                       animations: { self.place() },
                       completion: { _ in self.isInteracting = false })
    }

    /// 누르고 있는 동안 손잡이를 옆으로 늘립니다.
    ///
    /// 켜진 쪽은 오른쪽 끝에 붙어 있어서, 늘어난 만큼 왼쪽으로 당겨야 트랙을 안 넘칩니다.
    private func stretchKnob() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }

        let width = Self.knobDiameter + Self.pressedStretch
        let x = knobX(on: storedIsOn) - (storedIsOn ? Self.pressedStretch : 0)

        UIView.animate(withDuration: 0.15,
                       delay: 0,
                       options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.knob.frame = CGRect(x: x, y: Self.knobInset,
                                     width: width, height: Self.knobDiameter)
        }
    }

    // MARK: - 손가락

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        isInteracting = true
        didDrag = false
        dragStartX = touch.location(in: self).x
        knobStartX = knobX(on: storedIsOn)
        stretchKnob()
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let dx = touch.location(in: self).x - dragStartX
        guard didDrag || abs(dx) > Self.dragSlop else { return true }

        if !didDrag {
            didDrag = true
            // 늘어나던 애니메이션을 끊고 원래 폭으로 돌립니다. 안 끊으면 손가락을
            // 따라가는 중에도 애니메이션이 폭을 계속 덮어씁니다.
            knob.layer.removeAllAnimations()
            knob.frame.size.width = Self.knobDiameter
        }

        // 트랙 밖으로는 안 나가게 양 끝에서 끊습니다.
        let x = min(max(knobStartX + dx, Self.knobInset), Self.knobInset + Self.travel)
        knob.frame.origin.x = x

        // 끄는 동안에도 트랙 색이 따라 변해야 자연스럽습니다.
        let progress = (x - Self.knobInset) / Self.travel
        track.backgroundColor = Self.offColor.blended(to: Self.onColor, ratio: progress)
        return true
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        // 끌었으면 손잡이가 멈춘 쪽으로, 그냥 눌렀으면 반대쪽으로 넘깁니다.
        let next = didDrag ? (knob.frame.midX > bounds.width / 2) : !storedIsOn
        let changed = next != storedIsOn

        storedIsOn = next
        updateAccessibility()

        // 끌어 놓고 보니 원래 자리여도, 손잡이는 끝에 붙여 줘야 합니다.
        // 그래서 값이 그대로일 때도 애니메이션은 항상 돌립니다.
        animateToState(animated: true)

        if changed { sendActions(for: .valueChanged) }
    }

    override func cancelTracking(with event: UIEvent?) {
        didDrag = false
        animateToState(animated: true)
    }

    // MARK: - 접근성

    private func updateAccessibility() {
        accessibilityValue = storedIsOn ? "켜짐" : "꺼짐"
    }

    override func accessibilityActivate() -> Bool {
        setOn(!storedIsOn, animated: true)
        sendActions(for: .valueChanged)
        return true
    }
}

private extension UIColor {

    /// 두 색 사이를 비율로 섞습니다. 끌고 있는 동안 트랙 색을 따라 바꾸는 데 씁니다.
    func blended(to other: UIColor, ratio: CGFloat) -> UIColor {
        let t = min(max(ratio, 0), 1)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * t,
                       green: g1 + (g2 - g1) * t,
                       blue: b1 + (b2 - b1) * t,
                       alpha: a1 + (a2 - a1) * t)
    }
}
