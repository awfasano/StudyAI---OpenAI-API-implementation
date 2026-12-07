import UIKit
import RevenueCat
import SafariServices

final class PayWallViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let contentView = UIView()
    private let stack = UIStackView()
    private let header = PayWallHeaderView()
    private let headlineLabel = UILabel()
    private let heroView = PayWallDescriptionView()
    private let monthlyButton = PlanOptionButton(type: .system)
    private let annualButton = PlanOptionButton(type: .system)
    private let packageStatusLabel = UILabel()
    private let retryButton = UIButton(type: .system)
    private let renewalLabel = UILabel()
    private let migrationLabel = UILabel()
    private let privacyButton = UIButton(type: .system)
    private let termsButton = UIButton(type: .system)
    private let activity = UIActivityIndicatorView(style: .medium)
    private var monthlyPackage: Package?
    private var annualPackage: Package?
    private var selectedPackage: Package?
    private var packagesRequestID: UUID?
    private var isBilling = false

    let buyButton = UIButton(type: .system)
    let restorePurchases = UIButton(type: .system)
    var segueID: String?

    override func viewDidLoad() {
        super.viewDidLoad()
        AIcademyTheme.applyBackground(to: view)
        title = "Premium"
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close,
            target: self, action: #selector(didTapClose))
        configureContent()
        configureLayout()
        loadPackages()
    }

    private func configureContent() {
        headlineLabel.font = UIFontMetrics(forTextStyle: .largeTitle)
            .scaledFont(for: .systemFont(ofSize: 30, weight: .heavy))
        headlineLabel.adjustsFontForContentSizeCategory = true
        headlineLabel.numberOfLines = 0
        headlineLabel.textAlignment = .center
        headlineLabel.textColor = AIcademyTheme.ink
        headlineLabel.text = "More room to learn"
        headlineLabel.accessibilityTraits.insert(.header)

        for label in [packageStatusLabel, renewalLabel, migrationLabel] {
            label.numberOfLines = 0
            label.adjustsFontForContentSizeCategory = true
            label.font = .preferredFont(forTextStyle: .footnote)
            label.textColor = AIcademyTheme.ink
        }
        packageStatusLabel.textAlignment = .center
        packageStatusLabel.accessibilityIdentifier = "paywall.status"
        renewalLabel.accessibilityIdentifier = "paywall.renewal"
        migrationLabel.accessibilityIdentifier = "paywall.migration"
        migrationLabel.text = IAPManager.shared.migrationMessage()
        migrationLabel.isHidden = migrationLabel.text?.isEmpty != false

        configureButton(monthlyButton, title: "Monthly — loading…", bordered: true)
        configureButton(annualButton, title: "Annual — loading…", bordered: true)
        configureButton(buyButton, title: "Loading plans…", filled: true)
        configureButton(restorePurchases, title: "Restore purchases")
        configureButton(retryButton, title: "Try loading plans again")
        configureButton(privacyButton, title: "Privacy Policy")
        configureButton(termsButton, title: "Terms of Use (EULA)")
        monthlyButton.accessibilityIdentifier = "paywall.monthly"
        annualButton.accessibilityIdentifier = "paywall.annual"
        buyButton.accessibilityIdentifier = "paywall.subscribe"
        restorePurchases.accessibilityIdentifier = "paywall.restore"
        retryButton.accessibilityIdentifier = "paywall.retry"
        privacyButton.accessibilityIdentifier = "paywall.privacy"
        termsButton.accessibilityIdentifier = "paywall.terms"
        privacyButton.accessibilityTraits.insert(.link)
        termsButton.accessibilityTraits.insert(.link)
        monthlyButton.addTarget(self, action: #selector(selectMonthly), for: .touchUpInside)
        annualButton.addTarget(self, action: #selector(selectAnnual), for: .touchUpInside)
        buyButton.addTarget(self, action: #selector(didTapBuyPremium), for: .touchUpInside)
        restorePurchases.addTarget(self, action: #selector(didTapRestore), for: .touchUpInside)
        retryButton.addTarget(self, action: #selector(retryLoadingPlans), for: .touchUpInside)
        privacyButton.addTarget(self, action: #selector(showPrivacy), for: .touchUpInside)
        termsButton.addTarget(self, action: #selector(showTerms), for: .touchUpInside)
        activity.hidesWhenStopped = true
        updateRenewalDisclosure()
    }

    private func configureButton(_ button: UIButton, title: String, bordered: Bool = false, filled: Bool = false) {
        var configuration = UIButton.Configuration.plain()
        configuration.title = title
        configuration.titleAlignment = .center
        configuration.titleLineBreakMode = .byWordWrapping
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)
        configuration.baseForegroundColor = filled ? .white : AIcademyTheme.ink
        configuration.background.backgroundColor = filled ? AIcademyTheme.ink : (bordered ? AIcademyTheme.surface : .clear)
        configuration.background.cornerRadius = 18
        configuration.background.strokeColor = AIcademyTheme.ink
        configuration.background.strokeWidth = bordered ? 2 : 0
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = UIFont.preferredFont(forTextStyle: .headline)
            return attributes
        }
        button.configuration = configuration
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.titleLabel?.numberOfLines = 0
        let minimumHeight = button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        minimumHeight.priority = .defaultHigh // Hidden arranged views must be allowed to collapse.
        minimumHeight.isActive = true
    }

    private func configureLayout() {
        scrollView.accessibilityIdentifier = "paywall.scroll"
        scrollView.alwaysBounceVertical = true
        stack.axis = .vertical
        stack.spacing = 14
        stack.alignment = .fill
        view.addSubview(scrollView)
        scrollView.addSubview(contentView)
        contentView.addSubview(stack)
        for item in [scrollView, contentView, stack] { item.translatesAutoresizingMaskIntoConstraints = false }
        for item in [header, headlineLabel, heroView, monthlyButton, annualButton, activity,
                     packageStatusLabel, retryButton, buyButton, renewalLabel, restorePurchases,
                     privacyButton, termsButton, migrationLabel] {
            stack.addArrangedSubview(item)
        }
        header.isAccessibilityElement = false
        header.accessibilityElementsHidden = true
        let preferredWidth = stack.widthAnchor.constraint(equalTo: contentView.widthAnchor, constant: -40)
        preferredWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -24),
            stack.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: contentView.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -20),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 560), preferredWidth,
            header.heightAnchor.constraint(equalToConstant: 128)
        ])
    }

    private func loadPackages() {
        guard !isBilling, packagesRequestID == nil else { return }
        let requestID = UUID()
        packagesRequestID = requestID
        monthlyPackage = nil
        annualPackage = nil
        selectedPackage = nil
        setTitle("Monthly — loading…", on: monthlyButton)
        setTitle("Annual — loading…", on: annualButton)
        packageStatusLabel.text = "Loading prices from the App Store…"
        retryButton.isHidden = true
        activity.startAnimating()
        updateControls()
        updateRenewalDisclosure()
        IAPManager.shared.fetchPremiumPackages { [weak self] monthly, annual in
            DispatchQueue.main.async {
                guard let self, self.packagesRequestID == requestID else { return }
                self.finishLoading(monthly: monthly, annual: annual)
            }
        }
        // A delayed SDK callback must not replace the result of a later retry.
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { [weak self] in
            guard let self, self.packagesRequestID == requestID else { return }
            self.finishLoading(monthly: nil, annual: nil)
        }
    }

    private func finishLoading(monthly: Package?, annual: Package?) {
        packagesRequestID = nil
        activity.stopAnimating()
        // Never label a misconfigured or non-subscription product as a monthly/annual plan.
        monthlyPackage = monthly.flatMap { Self.matches($0, annual: false) ? $0 : nil }
        annualPackage = annual.flatMap { Self.matches($0, annual: true) ? $0 : nil }
        selectedPackage = monthlyPackage ?? annualPackage
        updatePlanButton(monthlyButton, name: "Monthly", package: monthlyPackage)
        updatePlanButton(annualButton, name: "Annual", package: annualPackage)
        if selectedPackage == nil {
            packageStatusLabel.text = "Plans are unavailable right now. Check your connection and try again. You can still restore an existing purchase."
        } else if monthlyPackage == nil || annualPackage == nil {
            packageStatusLabel.text = "Only one plan is currently available. Its full price and renewal period are shown above."
        } else {
            packageStatusLabel.text = "Choose a plan. Both include the same Premium benefits."
        }
        retryButton.isHidden = monthlyPackage != nil && annualPackage != nil
        updateControls()
        updateRenewalDisclosure()
    }

    private static func matches(_ package: Package, annual: Bool) -> Bool {
        guard let period = package.storeProduct.subscriptionPeriod, period.value > 0 else { return false }
        return annual ? (period.unit == .year && period.value == 1) || (period.unit == .month && period.value == 12)
                      : period.unit == .month && period.value == 1
    }

    private static func billingPeriod(_ package: Package) -> String? {
        guard let period = package.storeProduct.subscriptionPeriod, period.value > 0 else { return nil }
        var components = DateComponents()
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        switch period.unit {
        case .day: components.day = period.value; formatter.allowedUnits = [.day]
        case .week: components.weekOfMonth = period.value; formatter.allowedUnits = [.weekOfMonth]
        case .month: components.month = period.value; formatter.allowedUnits = [.month]
        case .year: components.year = period.value; formatter.allowedUnits = [.year]
        @unknown default: return nil
        }
        return formatter.string(from: components)
    }

    private func updatePlanButton(_ button: UIButton, name: String, package: Package?) {
        let selected = package != nil && package?.identifier == selectedPackage?.identifier
        if let package, let period = Self.billingPeriod(package) {
            setTitle("\(selected ? "✓ " : "")\(name)\n\(package.storeProduct.localizedPriceString) every \(period)", on: button)
        } else {
            setTitle("\(name)\nCurrently unavailable", on: button)
        }
        button.configuration?.baseForegroundColor = selected ? .white : AIcademyTheme.ink
        button.configuration?.background.backgroundColor = selected ? AIcademyTheme.ink : AIcademyTheme.surface
        Self.updatePlanAccessibility(button, selected: selected)
    }

    static func updatePlanAccessibility(_ button: UIButton, selected: Bool) {
        button.accessibilityValue = selected ? "Selected" : nil
        // PlanOptionButton reports .selected and .notEnabled from live control
        // state; fixed custom traits would freeze the enabled state.
        button.isSelected = selected
    }

    private func updateRenewalDisclosure() {
        let price: String
        if let package = selectedPackage, let period = Self.billingPeriod(package) {
            price = "The selected plan is \(package.storeProduct.localizedPriceString) every \(period). "
        } else { price = "The full price and billing period will appear when plans load. " }
        renewalLabel.text = price + "Payment is charged to your Apple Account at confirmation, unless an eligible trial or offer shown by the App Store applies. The subscription automatically renews unless canceled at least 24 hours before the current period ends. Your account is charged for renewal within 24 hours before the period ends. Manage or cancel in Settings › your Apple Account › Subscriptions. Deleting AIcademy or your AIcademy account does not cancel an App Store subscription."
    }

    private func updateControls() {
        buyButton.isEnabled = !isBilling && packagesRequestID == nil && selectedPackage != nil
        restorePurchases.isEnabled = !isBilling
        monthlyButton.isEnabled = !isBilling && monthlyPackage != nil
        annualButton.isEnabled = !isBilling && annualPackage != nil
        retryButton.isEnabled = !isBilling && packagesRequestID == nil
        privacyButton.isEnabled = !isBilling
        termsButton.isEnabled = !isBilling
        navigationItem.rightBarButtonItem?.isEnabled = !isBilling
        isModalInPresentation = isBilling
        if isBilling { setTitle("Waiting for the App Store…", on: buyButton) }
        else if let package = selectedPackage, let period = Self.billingPeriod(package) {
            setTitle("Subscribe for \(package.storeProduct.localizedPriceString) every \(period)", on: buyButton)
        } else { setTitle(packagesRequestID == nil ? "Plans unavailable" : "Loading plans…", on: buyButton) }
        for button in [buyButton, monthlyButton, annualButton] { button.alpha = button.isEnabled ? 1 : 0.55 }
    }

    private func select(package: Package) {
        guard !isBilling, packagesRequestID == nil else { return }
        selectedPackage = package
        updatePlanButton(monthlyButton, name: "Monthly", package: monthlyPackage)
        updatePlanButton(annualButton, name: "Annual", package: annualPackage)
        updateControls()
        updateRenewalDisclosure()
    }

    private func setTitle(_ title: String, on button: UIButton) { button.configuration?.title = title }
    private func setBilling(_ active: Bool) { isBilling = active; updateControls() }

    private func showBillingMessage(title: String, message: String) {
        guard viewIfLoaded?.window != nil else { return }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    @objc private func didTapBuyPremium() {
        guard !isBilling, packagesRequestID == nil, let selectedPackage else { return }
        setBilling(true)
        IAPManager.shared.purchase(package: selectedPackage) { [weak self] result in
            guard let self else { return }
            self.setBilling(false)
            switch result {
            case .success(true): self.completePremiumFlow()
            case .success(false): self.showBillingMessage(title: "Premium Not Active", message: "The App Store finished without an active Premium entitlement. Try Restore Purchases or check your subscription in Settings.")
            case .failure(StudyPurchaseError.cancelled): break
            case .failure(StudyPurchaseError.verificationPending): self.showBillingMessage(title: "Premium Verification Pending", message: StudyPurchaseError.verificationPending.localizedDescription)
            case .failure(let error): self.showBillingMessage(title: "Purchase Did Not Complete", message: error.localizedDescription)
            }
        }
    }

    @objc private func didTapRestore() {
        guard !isBilling else { return }
        setBilling(true)
        let indicator = Indicator()
        indicator.alert.title = "Restoring..."
        indicator.showIndicator()
        IAPManager.shared.restore { [weak self] result in
            indicator.hideIndicator {
                guard let self else { return }
                self.setBilling(false)
                switch result {
                case .success(true): self.completePremiumFlow()
                case .success(false): self.showBillingMessage(title: "Nothing to Restore", message: "No active Premium purchase was found for this account.")
                case .failure(let error): self.showBillingMessage(title: "Restore Did Not Complete", message: error.localizedDescription)
                }
            }
        }
    }

    @objc private func selectMonthly() { if let package = monthlyPackage { select(package: package) } }
    @objc private func selectAnnual() { if let package = annualPackage { select(package: package) } }
    @objc private func retryLoadingPlans() { loadPackages() }
    @objc private func showPrivacy() { present(SFSafariViewController(url: AppConfig.privacyPolicyURL), animated: true) }
    @objc private func showTerms() { present(SFSafariViewController(url: AppConfig.termsOfUseURL), animated: true) }
    @objc private func didTapClose() { guard !isBilling else { return }; dismiss(animated: true) }

    private func completePremiumFlow() {
        if let segueID { performSegue(withIdentifier: segueID, sender: self) }
        else if navigationController?.presentingViewController != nil { navigationController?.dismiss(animated: true) }
        else if presentingViewController != nil { dismiss(animated: true) }
    }
}

/// A plan choice whose accessibility traits always follow its current state.
/// Newer iOS versions no longer derive these traits for every UIButton, and a
/// stored trait value would go stale when billing enables or disables a plan.
final class PlanOptionButton: UIButton {
    override var accessibilityTraits: UIAccessibilityTraits {
        get {
            var traits = super.accessibilityTraits.union(.button)
            if isSelected { traits.insert(.selected) } else { traits.remove(.selected) }
            if isEnabled { traits.remove(.notEnabled) } else { traits.insert(.notEnabled) }
            return traits
        }
        set { super.accessibilityTraits = newValue }
    }
}
