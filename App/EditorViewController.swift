import MarkdownKit
import UIKit
import UniformTypeIdentifiers

/// The editing canvas for one document, on iPhone and iPad.
///
/// The same TextKit 1 engine as the Mac app: `MarkdownTextStorage` styles
/// and conceals the markdown, `MarkdownLayoutManager` draws cards, rules,
/// tables, images and formulas. The line the caret is on shows its markdown.
final class EditorViewController: UIViewController {
    let file: MarkdownFile
    let storage: MarkdownTextStorage
    let textView: MarkdownTextView
    private let layoutManager = MarkdownLayoutManager()
    private let textContainer = NSTextContainer(size: CGSize(width: 320, height: CGFloat.greatestFiniteMagnitude))
    private let input: MarkdownInputHandler
    /// The commands typing `/` offers.
    let slashMenu = SlashMenu()
    private(set) var theme: Theme

    /// The clipboard the link command reads.
    var pasteboard: UIPasteboard { .general }

    var table: TableEditor { TableEditor(storage: storage, textView: textView) }

    /// Width of the centred text column.
    private var lineWidth: CGFloat { CGFloat(Settings().lineWidth) }

    init(file: MarkdownFile) {
        self.file = file
        let settings = Settings()
        theme = Theme.current(for: NSAppearance(traits: UITraitCollection.current), settings: settings)
        storage = MarkdownTextStorage(theme: theme)
        storage.extensions = settings.extensions
        storage.numberHeadings = settings.numberHeadings
        storage.syntax = file.syntax
        storage.baseURL = file.fileURL
        storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: file.text)
        input = MarkdownInputHandler(storage: storage)

        layoutManager.addTextContainer(textContainer)
        textContainer.widthTracksTextView = false
        textContainer.heightTracksTextView = false
        // The storage first: a text view made over a layout manager with no
        // storage makes an empty one of its own, and answers `textStorage`
        // with that ever after.
        storage.addLayoutManager(layoutManager)
        textView = MarkdownTextView(frame: .zero, textContainer: textContainer)
        super.init(nibName: nil, bundle: nil)

        file.currentText = { [weak self] in self?.storage.string ?? "" }
        file.onReload = { [weak self] text in self?.takeChangeFromDisk(text) }
        NotificationCenter.default.addObserver(
            self, selector: #selector(settingsDidChange), name: Settings.didChange, object: nil
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: - View

    override func viewDidLoad() {
        super.viewDidLoad()
        configureTextView()
        view.addSubview(textView)
        textView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: view.topAnchor),
            textView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            textView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
        ])

        slashMenu.host = view
        slashMenu.onChoose = { [weak self] command in self?.runSlashCommand(command) }

        configureNavigationItem()
        applyTheme(theme)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _) in
            self.applyTheme(.current(for: NSAppearance(traits: self.traitCollection)))
        }
        registerForTraitChanges([UITraitHorizontalSizeClass.self]) { (self: Self, _) in
            self.view.setNeedsLayout()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // A new, empty document is for writing in straight away.
        if storage.length == 0 { textView.becomeFirstResponder() }
    }

    private func configureTextView() {
        textView.delegate = self
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsEditingTextAttributes = false
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        textView.contentInsetAdjustmentBehavior = .automatic
        textView.isFindInteractionEnabled = true
        textView.textContainer.lineFragmentPadding = 5
        textView.onToggleInline = { [weak self] delimiter in self?.toggleInline(delimiter) }

        // Markdown is plain text; smart substitutions corrupt it.
        let isCode = storage.isCodeFile
        let settings = Settings()
        textView.smartQuotesType = settings.smartQuotes && !isCode ? .yes : .no
        textView.smartDashesType = settings.smartQuotes && !isCode ? .yes : .no
        textView.smartInsertDeleteType = .no
        textView.autocorrectionType = isCode ? .no : .default
        textView.autocapitalizationType = isCode ? .none : .sentences
        textView.spellCheckingType = settings.spellCheck && !isCode ? .yes : .no
        textView.dataDetectorTypes = []
        isKeyboardForCode = isCode

        if traitCollection.userInterfaceIdiom == .phone {
            textView.inputAccessoryView = makeAccessoryBar()
        } else {
            configureShortcutsBar()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutColumn()
    }

    /// Centres a column of the chosen width, with a margin either side on
    /// a narrow screen. The column is padding inside the text view, so a tap
    /// beside it still places the caret.
    private func layoutColumn() {
        let width = textView.bounds.width
        guard width > 40 else { return }
        let isCompact = traitCollection.horizontalSizeClass == .compact
        let margin: CGFloat = isCompact ? 14 : 28
        let column = max(100, min(lineWidth, width - 2 * margin))
        let inset = max(margin, ((width - column) / 2).rounded(.down))
        let vertical: CGFloat = isCompact ? min(16, CGFloat(Settings().padding)) : CGFloat(Settings().padding)
        let insets = UIEdgeInsets(top: vertical, left: inset, bottom: vertical + 40, right: inset)
        if textView.textContainerInset != insets {
            textView.textContainerInset = insets
        }
        if abs(textContainer.size.width - column) > 0.5 {
            textContainer.size = CGSize(width: column, height: CGFloat.greatestFiniteMagnitude)
        }
        storage.maxImageWidth = column - 2 * textContainer.lineFragmentPadding
    }

    // MARK: - Theme and settings

    func applyTheme(_ theme: Theme) {
        self.theme = theme
        layoutManager.theme = theme
        storage.theme = theme
        view.backgroundColor = theme.canvas
        textView.backgroundColor = theme.canvas
        textView.tintColor = theme.accent
        // What typing starts with, before the storage styles it; the caret
        // on an empty line is sized from these alone.
        let typingStyle = NSMutableParagraphStyle()
        typingStyle.lineHeightMultiple = theme.lineHeight
        textView.typingAttributes = [
            .font: theme.body,
            .foregroundColor: theme.text,
            .paragraphStyle: typingStyle.copy() as! NSParagraphStyle,
        ]
        navigationController?.navigationBar.tintColor = theme.accent
    }

    @objc private func settingsDidChange() {
        let settings = Settings()
        storage.extensions = settings.extensions
        storage.numberHeadings = settings.numberHeadings
        applyTheme(.current(for: NSAppearance(traits: traitCollection), settings: settings))
        view.setNeedsLayout()
    }

    // MARK: - The document

    private func documentDidChange() {
        file.updateChangeCount(.done)
    }

    /// The file changed elsewhere, as another device syncing it: the editor
    /// shows what is on disk, as one undoable change.
    private func takeChangeFromDisk(_ text: String) {
        guard text != storage.string else { return }
        let selection = textView.selectedRange
        textView.replaceAsUndoStep(NSRange(location: 0, length: storage.length), with: text, actionName: nil)
        textView.setSelectedRange(NSRange(location: min(selection.location, storage.length), length: 0))
        file.updateChangeCount(.undone)
    }

    @objc private func close() {
        textView.resignFirstResponder()
        let file = self.file
        dismiss(animated: true) {
            file.close(completionHandler: nil)
        }
    }

    // MARK: - The keyboard in code

    /// In code the keyboard types what it is given: no capitals at the start
    /// of a line, no corrections, no spelling marks, no smart quotes. Prose
    /// gets them back as Settings has them.
    private func updateKeyboardForCode() {
        let location = textView.selectedRange.location
        let inBlock = storage.isCodeFile || (storage.structure.info(forLine: storage.line(at: location))?.kind.isCode ?? false)
        let inSpan = location > 0 && location <= storage.length
            && storage.attribute(.mdInlineCode, at: location - 1, effectiveRange: nil) != nil
        let isCode = inBlock || inSpan
        guard isCode != isKeyboardForCode else { return }
        isKeyboardForCode = isCode
        let settings = Settings()
        let smart = settings.smartQuotes && !isCode
        textView.autocapitalizationType = isCode ? .none : .sentences
        textView.autocorrectionType = isCode ? .no : .default
        textView.spellCheckingType = settings.spellCheck && !isCode ? .yes : .no
        textView.smartQuotesType = smart ? .yes : .no
        textView.smartDashesType = smart ? .yes : .no
        if textView.isFirstResponder { textView.reloadInputViews() }
    }

    private var isKeyboardForCode = false

    // MARK: - Showing the markdown being edited

    /// Redraws every frame while text glides after a reveal.
    private var revealLink: CADisplayLink?
    /// Set while an edit is under way, so the reveal it causes does not animate.
    private var isTyping = false

    /// Shows the markdown of the lines the selection covers, while editing.
    /// Reading, with the keyboard away, every line shows rendered.
    func updateRevealedLines() {
        guard textView.isFirstResponder else {
            if storage.revealedLines != nil { storage.revealedLines = nil }
            return
        }
        let selection = textView.selectedRange
        let first = storage.line(at: selection.location)
        let last = storage.lastLine(of: selection)
        // The caret never sits in a fold: moving into one opens it.
        for line in [first, last] where storage.isHidden(line: line) {
            storage.reveal(line: line)
        }
        let revealed = last - first <= 100 ? first...last : last...last
        guard revealed != storage.revealedLines else { return }
        let lines = [storage.revealedLines, revealed].compactMap(\.self).map(storage.characterRange(forLines:))
        let isShort = lines.reduce(0) { $0 + $1.length } <= 20_000
        if !isTyping, isShort, Motion.isEnabled, view.window != nil {
            if layoutManager.animateReveal(across: lines, change: { storage.revealedLines = revealed }) {
                startRevealAnimation()
            }
        } else {
            storage.revealedLines = revealed
        }
    }

    private func startRevealAnimation() {
        guard revealLink == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(revealTick))
        link.add(to: .main, forMode: .common)
        revealLink = link
    }

    @objc private func revealTick() {
        if layoutManager.revealMotion?.isFinished ?? true {
            layoutManager.revealMotion = nil
            revealLink?.invalidate()
            revealLink = nil
        }
        let inset = textView.textContainerInset
        let visible = CGRect(origin: textView.contentOffset, size: textView.bounds.size)
            .offsetBy(dx: -inset.left, dy: -inset.top)
        let glyphs = layoutManager.glyphRange(forBoundingRect: visible, in: textContainer)
        layoutManager.invalidateDisplay(forGlyphRange: glyphs)
    }

    // MARK: - Navigation bar

    private func configureNavigationItem() {
        navigationItem.title = file.displayName
        navigationItem.style = .editor
        navigationItem.documentProperties = UIDocumentProperties(url: file.fileURL)
        navigationItem.largeTitleDisplayMode = .never
        let back = UIBarButtonItem(
            image: UIImage(systemName: "chevron.backward"), style: .plain, target: self, action: #selector(close)
        )
        back.accessibilityLabel = String(localized: "Documents")
        navigationItem.leftBarButtonItem = back

        let more = UIBarButtonItem(image: UIImage(systemName: "ellipsis"), menu: moreMenu())
        more.accessibilityLabel = String(localized: "More")
        let preview = UIBarButtonItem(
            image: UIImage(systemName: "doc.richtext"), style: .plain, target: self, action: #selector(showPreview(_:))
        )
        preview.accessibilityLabel = String(localized: "Preview")
        var items = [more, preview]
        if traitCollection.userInterfaceIdiom != .phone {
            let format = UIBarButtonItem(image: UIImage(systemName: "textformat"), menu: formatMenu())
            format.accessibilityLabel = String(localized: "Format")
            items.append(format)
        }
        navigationItem.rightBarButtonItems = items
    }

    private func formatMenu() -> UIMenu {
        UIMenu(children: [
            UIMenu(options: .displayInline, children: EditorCommands.inline.map { $0.action(target: self) }),
            UIMenu(
                title: String(localized: "Heading"), image: UIImage(systemName: "textformat.size"),
                children: EditorCommands.headings.map { $0.action(target: self) }
            ),
            UIMenu(options: .displayInline, children: EditorCommands.blocks.map { $0.action(target: self) }),
        ])
    }

    private func moreMenu() -> UIMenu {
        UIMenu(children: [
            UIDeferredMenuElement.uncached { [weak self] completion in
                guard let self else { return completion([]) }
                let source = UIAction(
                    title: EditorCommands.sourceMode.title, image: UIImage(systemName: EditorCommands.sourceMode.image),
                    state: storage.sourceMode ? .on : .off
                ) { [weak self] _ in self?.toggleSourceMode(nil) }
                completion([
                    UIMenu(options: .displayInline, children: [
                        source,
                        EditorCommands.outline.action(target: self),
                        UIAction(title: String(localized: "Find"), image: UIImage(systemName: "magnifyingglass")) { [weak self] _ in
                            self?.textView.findInteraction?.presentFindNavigator(showingReplace: false)
                        },
                    ]),
                    UIMenu(options: .displayInline, children: [
                        UIAction(title: String(localized: "Share"), image: UIImage(systemName: "square.and.arrow.up")) { [weak self] _ in
                            self?.shareDocument()
                        },
                    ]),
                    settingsMenu(),
                ])
            },
        ])
    }

    private func settingsMenu() -> UIMenu {
        let settings = Settings()
        let themes = ThemeCatalog.allNames().map { name in
            UIAction(title: name, state: settings.themeName == name ? .on : .off) { _ in
                Settings().themeName = name
                Settings.notifyChanged()
            }
        }
        let size = UIMenu(title: String(localized: "Text Size"), image: UIImage(systemName: "textformat.size"), options: .displayInline, children: [
            UIAction(title: String(localized: "Smaller"), image: UIImage(systemName: "textformat.size.smaller")) { _ in
                Settings().fontSize = max(9, Settings().fontSize - 1)
                Settings.notifyChanged()
            },
            UIAction(title: String(localized: "Larger"), image: UIImage(systemName: "textformat.size.larger")) { _ in
                Settings().fontSize = min(48, Settings().fontSize + 1)
                Settings.notifyChanged()
            },
        ])
        return UIMenu(options: .displayInline, children: [
            UIMenu(title: String(localized: "Theme"), image: UIImage(systemName: "paintpalette"), children: themes),
            size,
        ])
    }

    private func shareDocument() {
        file.save(to: file.fileURL, for: .forOverwriting) { [weak self] _ in
            MainActor.assumeIsolated { self?.presentShareSheet() }
        }
    }

    private func presentShareSheet() {
        let share = UIActivityViewController(activityItems: [file.fileURL], applicationActivities: nil)
        share.popoverPresentationController?.sourceItem = navigationItem.rightBarButtonItems?.first
        present(share, animated: true)
    }

    // MARK: - Keyboard bars

    /// Formatting above the keyboard on iPhone, where there is no menu bar
    /// and no Tab key.
    private func makeAccessoryBar() -> UIView {
        let bar = UIInputView(frame: CGRect(x: 0, y: 0, width: 320, height: 48), inputViewStyle: .keyboard)
        bar.allowsSelfSizing = true
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceHorizontal = true
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 2
        stack.alignment = .center

        let insert = button(image: "plus.circle", label: String(localized: "Insert…"))
        insert.addAction(UIAction { [weak self] _ in self?.openSlashMenu() }, for: .primaryActionTriggered)
        stack.addArrangedSubview(insert)
        let heading = button(image: "textformat.size", label: String(localized: "Heading"))
        heading.menu = UIMenu(children: EditorCommands.headings.reversed().map { $0.action(target: self) })
        heading.showsMenuAsPrimaryAction = true
        stack.addArrangedSubview(heading)
        let commands = [
            EditorCommands.bold, EditorCommands.italic, EditorCommands.strikethrough, EditorCommands.inlineCode,
            EditorCommands.link, EditorCommands.bulletList, EditorCommands.numberedList, EditorCommands.taskList,
            EditorCommands.quote, EditorCommands.codeBlock, EditorCommands.table,
        ]
        for command in commands {
            let item = button(image: command.image, label: command.title)
            item.addAction(UIAction { [weak self] _ in self?.perform(command: command) }, for: .primaryActionTriggered)
            stack.addArrangedSubview(item)
        }
        let outdent = button(image: "decrease.indent", label: String(localized: "Outdent"))
        outdent.addAction(UIAction { [weak self] _ in self?.indent(by: -1) }, for: .primaryActionTriggered)
        let indent = button(image: "increase.indent", label: String(localized: "Indent"))
        indent.addAction(UIAction { [weak self] _ in self?.indent(by: 1) }, for: .primaryActionTriggered)
        stack.addArrangedSubview(outdent)
        stack.addArrangedSubview(indent)

        let dismiss = button(image: "keyboard.chevron.compact.down", label: String(localized: "Hide Keyboard"))
        dismiss.addAction(UIAction { [weak self] _ in self?.textView.resignFirstResponder() }, for: .primaryActionTriggered)

        bar.addSubview(scroll)
        bar.addSubview(dismiss)
        scroll.addSubview(stack)
        for view in [scroll, stack, dismiss] { view.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            bar.heightAnchor.constraint(equalToConstant: 48),
            scroll.leadingAnchor.constraint(equalTo: bar.safeAreaLayoutGuide.leadingAnchor),
            scroll.topAnchor.constraint(equalTo: bar.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bar.bottomAnchor),
            scroll.trailingAnchor.constraint(equalTo: dismiss.leadingAnchor),
            dismiss.trailingAnchor.constraint(equalTo: bar.safeAreaLayoutGuide.trailingAnchor, constant: -4),
            dismiss.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -6),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
        ])
        return bar
    }

    private func button(image: String, label: String) -> UIButton {
        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(systemName: image, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17))
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 9, bottom: 8, trailing: 9)
        let button = UIButton(configuration: configuration)
        button.tintColor = .label
        button.accessibilityLabel = label
        button.largeContentTitle = label
        button.showsLargeContentViewer = true
        return button
    }

    /// The shortcuts bar over the iPad keyboard: inline formats at its
    /// start, blocks at its end.
    private func configureShortcutsBar() {
        let assistant = textView.inputAssistantItem
        let insert = UIBarButtonItem(
            image: UIImage(systemName: "plus.circle"),
            primaryAction: UIAction(title: String(localized: "Insert…")) { [weak self] _ in self?.openSlashMenu() }
        )
        let inline = [insert] + [EditorCommands.bold, EditorCommands.italic, EditorCommands.link].map { command in
            UIBarButtonItem(image: UIImage(systemName: command.image), primaryAction: command.action(target: self))
        }
        let heading = UIBarButtonItem(
            image: UIImage(systemName: "textformat.size"),
            menu: UIMenu(children: EditorCommands.headings.reversed().map { $0.action(target: self) })
        )
        let blocks = UIBarButtonItem(
            image: UIImage(systemName: "list.bullet"),
            menu: UIMenu(children: EditorCommands.blocks.map { $0.action(target: self) })
        )
        assistant.leadingBarButtonGroups += [UIBarButtonItemGroup(barButtonItems: inline, representativeItem: nil)]
        assistant.trailingBarButtonGroups = [UIBarButtonItemGroup(barButtonItems: [heading, blocks], representativeItem: nil)]
            + assistant.trailingBarButtonGroups
    }

    // MARK: - Commands

    func perform(command: EditorCommands.Command) {
        guard canPerformAction(command.action, withSender: nil) else { return }
        if let argument = command.argument {
            setHeading(level: argument)
        } else {
            perform(command.action, with: nil)
        }
    }

    @objc func formatBold(_ sender: Any?) { toggleInline("**") }
    @objc func formatItalic(_ sender: Any?) { toggleInline("*") }
    @objc func formatStrikethrough(_ sender: Any?) { toggleInline("~~") }
    @objc func formatInlineCode(_ sender: Any?) { toggleInline("`") }
    @objc func formatLink(_ sender: Any?) { insertLink() }
    @objc func formatBulletList(_ sender: Any?) { toggleList(ordered: false) }
    @objc func formatNumberedList(_ sender: Any?) { toggleList(ordered: true) }
    @objc func formatTaskList(_ sender: Any?) { toggleList(ordered: false, task: true) }
    @objc func formatQuote(_ sender: Any?) { toggleQuote() }
    @objc func formatCodeBlock(_ sender: Any?) { insertCodeBlock() }
    @objc func insertTable(_ sender: Any?) { table.insertTable() }

    @objc func formatHeading(_ sender: Any?) {
        let level = ((sender as? UICommand)?.propertyList as? NSNumber)?.intValue ?? 0
        setHeading(level: level)
    }

    @objc func toggleSourceMode(_ sender: Any?) {
        storage.sourceMode.toggle()
    }

    @objc func backtab(_ sender: Any?) { indent(by: -1) }

    /// Tab and Shift-Tab: list nesting, code indentation, table cells.
    private func indent(by direction: Int) {
        let selector = direction > 0 ? #selector(NSResponder.insertTab(_:)) : #selector(NSResponder.insertBacktab(_:))
        if !input.handleCommand(selector, in: textView), direction > 0 {
            textView.insertText("\t", replacementRange: textView.selectedRange)
        }
    }

    @objc func showPreview(_ sender: Any?) {
        let preview = PreviewViewController(markdown: storage.string, title: file.displayName, baseURL: file.fileURL)
        let navigation = UINavigationController(rootViewController: preview)
        navigation.modalPresentationStyle = .pageSheet
        present(navigation, animated: true)
    }

    @objc func showOutline(_ sender: Any?) {
        let outline = OutlineViewController(headings: storage.headings) { [weak self] heading in
            self?.go(toLine: heading.line)
        }
        let navigation = UINavigationController(rootViewController: outline)
        navigation.modalPresentationStyle = .popover
        navigation.popoverPresentationController?.sourceItem = navigationItem.rightBarButtonItems?.first
        navigation.sheetPresentationController?.detents = [.medium(), .large()]
        navigation.sheetPresentationController?.prefersGrabberVisible = true
        present(navigation, animated: true)
    }

    private func go(toLine line: Int) {
        let range = storage.structure.index.contentRange(ofLine: line, in: storage.text)
        textView.becomeFirstResponder()
        textView.setSelectedRange(NSRange(location: NSMaxRange(range), length: 0))
        textView.scrollRangeToVisible(range)
    }

    override var keyCommands: [UIKeyCommand]? {
        var commands = [UIKeyCommand(input: "\t", modifierFlags: .shift, action: #selector(backtab(_:)))]
        // From a hardware keyboard, the arrows and Escape go to the slash
        // menu while it shows.
        if slashMenu.isShowing {
            commands += [
                UIKeyCommand(input: UIKeyCommand.inputUpArrow, modifierFlags: [], action: #selector(slashMenuUp(_:))),
                UIKeyCommand(input: UIKeyCommand.inputDownArrow, modifierFlags: [], action: #selector(slashMenuDown(_:))),
                UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(slashMenuCancel(_:))),
            ]
        }
        for command in commands { command.wantsPriorityOverSystemBehavior = true }
        return commands
    }

    @objc private func slashMenuUp(_ sender: Any?) { _ = handleSlashMenuKey(#selector(NSResponder.moveUp(_:))) }
    @objc private func slashMenuDown(_ sender: Any?) { _ = handleSlashMenuKey(#selector(NSResponder.moveDown(_:))) }
    @objc private func slashMenuCancel(_ sender: Any?) { _ = handleSlashMenuKey(#selector(NSResponder.cancelOperation(_:))) }

    /// Types a `/` where a command can start, opening the menu, for the
    /// keyboards that keep `/` a page away.
    private func openSlashMenu() {
        if !textView.isFirstResponder { textView.becomeFirstResponder() }
        let selection = textView.selectedRange
        var location = selection.location
        let text = storage.text
        let needsSpace = location > 0 && Unicode.Scalar(text.character(at: location - 1))
            .map { !CharacterSet.whitespacesAndNewlines.contains($0) } ?? true
        if storage.structure.info(forLine: storage.line(at: location))?.kind.isCode ?? false { return NSSound.beep() }
        textView.insertText(needsSpace ? " /" : "/", replacementRange: selection)
        if needsSpace { location += 1 }
        documentDidChange()
        guard canStartSlashCommand(at: location) else { return }
        slashMenu.pendingStart = location
        slashMenuTextDidChange()
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        let editing: Set<Selector> = [
            #selector(formatBold(_:)), #selector(formatItalic(_:)), #selector(formatStrikethrough(_:)),
            #selector(formatInlineCode(_:)), #selector(formatLink(_:)), #selector(formatBulletList(_:)),
            #selector(formatNumberedList(_:)), #selector(formatTaskList(_:)), #selector(formatQuote(_:)),
            #selector(formatCodeBlock(_:)), #selector(insertTable(_:)), #selector(formatHeading(_:)),
        ]
        if editing.contains(action) { return !storage.isCodeFile }
        return super.canPerformAction(action, withSender: sender)
    }

    override func validate(_ command: UICommand) {
        super.validate(command)
        if command.action == #selector(toggleSourceMode(_:)) {
            command.state = storage.sourceMode ? .on : .off
        }
    }

    // MARK: - Links

    /// A link's destination where the selection is, if any.
    private func link(at range: NSRange) -> String? {
        guard storage.length > 0 else { return nil }
        let location = min(range.location, storage.length - 1)
        return storage.attribute(.mdLink, at: location, effectiveRange: nil) as? String
    }

    private func open(link destination: String) {
        if destination.hasPrefix("#") {
            let slug = String(destination.dropFirst())
            if let heading = storage.headings.first(where: { $0.slug == slug }) { go(toLine: heading.line) }
            return
        }
        let url: URL?
        if let absolute = URL(string: destination), absolute.scheme != nil {
            url = absolute
        } else {
            let path = destination.removingPercentEncoding ?? destination
            url = URL(fileURLWithPath: path, relativeTo: file.fileURL.deletingLastPathComponent()).standardizedFileURL
        }
        guard let url else { return }
        if url.isFileURL {
            if let browser = presentingViewController as? DocumentBrowserViewController {
                dismiss(animated: true) {
                    browser.presentDocument(at: url)
                }
            }
            return
        }
        switch LinkPolicy.action(forScheme: url.scheme ?? "") {
        case .open:
            UIApplication.shared.open(url)
        case .confirm, .reveal:
            let alert = UIAlertController(
                title: String(localized: "Open this link?"), message: url.absoluteString, preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: String(localized: "Cancel"), style: .cancel))
            alert.addAction(UIAlertAction(title: String(localized: "Open"), style: .default) { _ in
                UIApplication.shared.open(url)
            })
            present(alert, animated: true)
        }
    }
}

// MARK: - UITextViewDelegate

extension EditorViewController: UITextViewDelegate {
    func textView(_ view: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        // Commands' own edits, and text being composed, go in as they are.
        guard !textView.isReplacingAsCommand, !textView.hasMarkedText() else { return true }
        isTyping = true
        DispatchQueue.main.async { [weak self] in self?.isTyping = false }

        // Pasted text keeps its own line endings; the editor's lines break
        // at `\n` alone, as the parser counts them.
        if text.contains("\r") {
            let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            textView.insertText(normalized, replacementRange: range)
            documentDidChange()
            return false
        }
        // Return and Tab choose from the slash menu while it shows.
        if text == "\n" || text == "\t", range.length == 0,
           handleSlashMenuKey(text == "\n" ? #selector(NSResponder.insertNewline(_:)) : #selector(NSResponder.insertTab(_:))) {
            return false
        }
        if text == "/", range.length == 0, canStartSlashCommand(at: range.location) {
            slashMenu.pendingStart = range.location
        }
        let selection = textView.selectedRange
        let handled: Bool
        switch text {
        case "\n":
            handled = input.handleCommand(#selector(NSResponder.insertNewline(_:)), in: textView)
        case "\t":
            handled = input.handleCommand(#selector(NSResponder.insertTab(_:)), in: textView)
        case "" where range.length == 1 && selection.length == 0 && NSMaxRange(range) == selection.location:
            handled = input.handleCommand(#selector(NSResponder.deleteBackward(_:)), in: textView)
        case "":
            handled = false
        default:
            handled = input.handleInsertion(of: text, in: textView, range: range)
        }
        if handled { documentDidChange() }
        return !handled
    }

    func textViewDidChange(_ view: UITextView) {
        documentDidChange()
        slashMenuTextDidChange()
    }

    func textViewDidChangeSelection(_ view: UITextView) {
        updateRevealedLines()
        slashMenuSelectionDidChange()
        updateKeyboardForCode()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        slashMenuDidScroll()
    }

    func textViewDidBeginEditing(_ view: UITextView) {
        updateRevealedLines()
    }

    func textViewDidEndEditing(_ view: UITextView) {
        updateRevealedLines()
        slashMenu.close()
    }

    func textView(_ view: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
        var actions = suggestedActions
        if let destination = link(at: range) {
            let open = UIAction(title: String(localized: "Open Link"), image: UIImage(systemName: "arrow.up.right.square")) { [weak self] _ in
                self?.open(link: destination)
            }
            actions.insert(open, at: 0)
        }
        if !storage.isCodeFile {
            actions.append(UIMenu(title: String(localized: "Format"), children: [
                UIMenu(options: .displayInline, children: EditorCommands.inline.map { $0.action(target: self) }),
                UIMenu(title: String(localized: "Heading"), children: EditorCommands.headings.map { $0.action(target: self) }),
                UIMenu(options: .displayInline, children: EditorCommands.blocks.map { $0.action(target: self) }),
            ]))
        }
        return UIMenu(children: actions)
    }
}
