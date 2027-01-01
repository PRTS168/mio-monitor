import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/glyph_icon.dart';
import 'package:prism_ui/icons/glyphs.dart';
import 'package:prism_ui/prism_ui.dart';

import 'mio_haptics.dart';

/// FlClash-style grouped list row built directly on prism_ui primitives.
///
/// Supports:
/// - plain tap or value display ([MioListItem])
/// - toggle row ([MioListItem.toggle])
/// - glass source-morph popup options ([MioListItem.options]) using PopupAnchor
/// - text input dialog ([MioListItem.input]) using showFloatingDialog + InputDialog
/// - open detail ([MioListItem.open]) using OpenContainer zoom on mobile and
///   showNestedExtend on wide screens
class MioListItem<T> extends StatelessWidget {
  final Widget? leading;
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final double? minVerticalPadding;
  final bool contextMenuEnabled;
  final List<PopupMenuItem> Function(BuildContext)? contextMenuBuilder;

  final bool _isToggle;
  final bool _value;
  final ValueChanged<bool>? onToggleChanged;

  final bool _isOptions;
  final List<T> _options;
  final T? _selectedValue;
  final String Function(T)? _optionLabel;
  final ValueChanged<T>? _onOptionChanged;
  final Set<T> _sectionStarts;

  final bool _isInput;
  final String _dialogTitle;
  final String _inputValue;
  final String? _suffixText;
  final String? _hintText;
  final String? _description;
  final ValueChanged<String?>? _onInputChanged;
  final FormFieldValidator<String>? _validator;
  final TextInputType? _keyboardType;

  final bool _isOpen;
  final WidgetBuilder? _openBuilder;

  const MioListItem({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.padding,
    this.minVerticalPadding,
    this.contextMenuEnabled = false,
    this.contextMenuBuilder,
  }) : _isToggle = false,
       _value = false,
       onToggleChanged = null,
       _isOptions = false,
       _options = const [],
       _selectedValue = null,
       _optionLabel = null,
       _onOptionChanged = null,
       _sectionStarts = const {},
       _isInput = false,
       _dialogTitle = '',
       _inputValue = '',
       _suffixText = null,
       _hintText = null,
       _description = null,
       _onInputChanged = null,
       _validator = null,
       _keyboardType = null,
       _isOpen = false,
       _openBuilder = null;

  const MioListItem.toggle({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    required bool value,
    required ValueChanged<bool>? onChanged,
    this.minVerticalPadding,
    this.contextMenuEnabled = false,
    this.contextMenuBuilder,
  }) : _isToggle = true,
       _value = value,
       onToggleChanged = onChanged,
       trailing = null,
       onTap = null,
       padding = null,
       _isOptions = false,
       _options = const [],
       _selectedValue = null,
       _optionLabel = null,
       _onOptionChanged = null,
       _sectionStarts = const {},
       _isInput = false,
       _dialogTitle = '',
       _inputValue = '',
       _suffixText = null,
       _hintText = null,
       _description = null,
       _onInputChanged = null,
       _validator = null,
       _keyboardType = null,
       _isOpen = false,
       _openBuilder = null;

  const MioListItem.options({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    required List<T> options,
    required T value,
    required String Function(T) textBuilder,
    required ValueChanged<T>? onChanged,
    Set<T> sectionStarts = const {},
    this.minVerticalPadding,
  }) : _isToggle = false,
       _value = false,
       onToggleChanged = null,
       _isOptions = true,
       _options = options,
       _selectedValue = value,
       _optionLabel = textBuilder,
       _onOptionChanged = onChanged,
       _sectionStarts = sectionStarts,
       trailing = null,
       onTap = null,
       padding = null,
       contextMenuEnabled = false,
       contextMenuBuilder = null,
       _isInput = false,
       _dialogTitle = '',
       _inputValue = '',
       _suffixText = null,
       _hintText = null,
       _description = null,
       _onInputChanged = null,
       _validator = null,
       _keyboardType = null,
       _isOpen = false,
       _openBuilder = null;

  const MioListItem.input({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    required String dialogTitle,
    required String value,
    String? suffixText,
    String? hintText,
    String? description,
    required ValueChanged<String?> onChanged,
    FormFieldValidator<String>? validator,
    TextInputType? keyboardType,
    this.minVerticalPadding,
  }) : _isInput = true,
       _dialogTitle = dialogTitle,
       _inputValue = value,
       _suffixText = suffixText,
       _hintText = hintText,
       _description = description,
       _onInputChanged = onChanged,
       _validator = validator,
       _keyboardType = keyboardType,
       trailing = null,
       onTap = null,
       padding = null,
       contextMenuEnabled = false,
       contextMenuBuilder = null,
       _isToggle = false,
       _value = false,
       onToggleChanged = null,
       _isOptions = false,
       _options = const [],
       _selectedValue = null,
       _optionLabel = null,
       _onOptionChanged = null,
       _sectionStarts = const {},
       _isOpen = false,
       _openBuilder = null;

  const MioListItem.open({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    required WidgetBuilder builder,
    this.minVerticalPadding,
    this.contextMenuEnabled = false,
    this.contextMenuBuilder,
  }) : _isOpen = true,
       _openBuilder = builder,
       onTap = null,
       padding = null,
       _isToggle = false,
       _value = false,
       onToggleChanged = null,
       _isOptions = false,
       _options = const [],
       _selectedValue = null,
       _optionLabel = null,
       _onOptionChanged = null,
       _sectionStarts = const {},
       _isInput = false,
       _dialogTitle = '',
       _inputValue = '',
       _suffixText = null,
       _hintText = null,
       _description = null,
       _onInputChanged = null,
       _validator = null,
       _keyboardType = null;

  static const _chevronInset = 6.0;

  RoundedSuperellipseBorder? _closedShapeOf(
    BuildContext context,
    ItemPosition? position,
  ) {
    if (position == null) return null;
    return AppShape.of(listItemRadiusOf(position));
  }

  Widget _buildRow(
    BuildContext context, {
    required ItemPosition? position,
    VoidCallback? onTap,
    Widget? trailing,
    double trailingInset = 0,
  }) {
    final action = onTap;
    final VoidCallback? onActivate = action == null
        ? null
        : () {
            MioHaptics.selection();
            action();
          };
    final effectiveTrailing = trailing ?? this.trailing;
    final insets = context.listInsets;
    final pad =
        padding ??
        EdgeInsetsDirectional.only(
          start: insets.leading,
          end: effectiveTrailing == null
              ? insets.leading
              : insets.trailing - trailingInset,
        );
    Widget row;
    if (position != null) {
      row = ItemPositionProvider(
        position: position,
        child: DecorationListItem(
          leading: leading,
          useItemIcon: leading != null,
          title: title,
          subtitle: subtitle,
          trailing: effectiveTrailing,
          contentPadding: pad,
          minVerticalPadding: minVerticalPadding,
          onPressed: onActivate,
        ),
      );
    } else {
      row = ListRow(
        leading: leading,
        useItemIcon: leading != null,
        title: title,
        subtitle: subtitle,
        trailing: effectiveTrailing,
        padding: pad,
        minVerticalPadding: minVerticalPadding ?? 8,
      );
      if (onActivate != null) {
        row = PressSurface(
          fill: Colors.transparent,
          shape: AppShape.all(AppCorner.md),
          onPressed: onActivate,
          child: row,
        );
      }
    }
    if (contextMenuEnabled || contextMenuBuilder != null) {
      row = ContextMenuRegion(
        menuBuilder: contextMenuBuilder,
        menuItems: contextMenuBuilder == null ? _defaultContextItems() : null,
        child: row,
      );
    }
    return row;
  }

  List<PopupMenuItem>? _defaultContextItems() => null;

  static const valueMaxWidth = 168.0;

  @override
  Widget build(BuildContext context) {
    final position = ItemPositionProvider.of(context)?.position;
    final chevronTrailing = trailing ?? const GlyphIcon(Glyphs.chevronForward);

    if (_isOpen) {
      final buildPage = _openBuilder!;
      if (!context.isMobileView) {
        return _buildRow(
          context,
          position: position,
          trailing: chevronTrailing,
          trailingInset: _chevronInset,
          onTap: () {
            showNestedExtend<dynamic>(
              context,
              forceFull: true,
              builder: buildPage,
            );
          },
        );
      }
      return OpenContainer<dynamic>(
        clipBehavior: Clip.none,
        transition: OpenContainerTransition.zoom,
        closedShape: _closedShapeOf(context, position),
        closedBuilder: (context, action) => _buildRow(
          context,
          position: position,
          trailing: chevronTrailing,
          trailingInset: _chevronInset,
          onTap: action,
        ),
        openBuilder: (context, close) => buildPage(context),
      );
    }

    if (_isToggle) {
      void change(bool value) {
        if (value == _value || onToggleChanged == null) return;
        MioHaptics.toggle();
        onToggleChanged!(value);
      }

      return _buildRow(
        context,
        position: position,
        onTap: onToggleChanged == null ? null : () => change(!_value),
        trailing: Switch(
          value: _value,
          onChanged: onToggleChanged == null ? null : change,
        ),
      );
    }

    if (_isOptions) {
      PopupOpen? openMenu;
      final labelOf = _optionLabel!;
      final selected = _selectedValue as T;
      final onPick = _onOptionChanged;
      final currentLabel = labelOf(selected);
      return _buildRow(
        context,
        position: position,
        trailingInset: 8,
        onTap: onPick == null ? null : () => openMenu?.call(),
        trailing: PopupAnchor(
          bare: true,
          targetBuilder: (open) {
            openMenu = open;
            return _OptionsValueCapsule(
              label: currentLabel,
              onPressed: onPick == null
                  ? null
                  : () {
                      MioHaptics.selection();
                      open();
                    },
            );
          },
          popupBuilder: (_) => PopupMenu(
            items: [
              for (final option in _options)
                PopupMenuItem(
                  label: labelOf(option),
                  checked: option == selected,
                  section: _sectionStarts.contains(option)
                      ? const PopupMenuSection()
                      : null,
                  onPressed: onPick == null || option == selected
                      ? null
                      : () {
                          MioHaptics.selection();
                          onPick(option);
                        },
                ),
            ],
          ),
        ),
      );
    }

    if (_isInput) {
      return _InputActionGate(
        builder: (onOpen) => _buildRow(
          context,
          position: position,
          trailing: chevronTrailing,
          trailingInset: _chevronInset,
          onTap: onOpen,
        ),
        onOpen: () async {
          final navContext = Navigator.of(context, rootNavigator: true).context;
          final value = await showFloatingDialog<String>(
            context: navContext,
            child: InputDialog(
              title: _dialogTitle,
              value: _inputValue,
              suffixText: _suffixText,
              hintText: _hintText,
              description: _description,
              keyboardType: _keyboardType,
              validator: _validator,
              selectAll: true,
            ),
          );
          if (context.mounted && value != null && value != _inputValue) {
            _onInputChanged?.call(value);
          }
        },
      );
    }

    return _buildRow(
      context,
      position: position,
      trailing: trailing,
      onTap: onTap,
    );
  }
}

class _InputActionGate extends StatefulWidget {
  const _InputActionGate({required this.builder, required this.onOpen});

  final Widget Function(VoidCallback? onOpen) builder;
  final Future<void> Function() onOpen;

  @override
  State<_InputActionGate> createState() => _InputActionGateState();
}

class _InputActionGateState extends State<_InputActionGate> {
  bool _opening = false;

  Future<void> _open() async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      await widget.onOpen();
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(_opening ? null : _open);
}

class _OptionsValueCapsule extends StatelessWidget {
  const _OptionsValueCapsule({required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 168),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.listValueStyle,
            ),
          ),
          const SizedBox(width: 4),
          GlyphIcon(
            Glyphs.chevronDown,
            size: 16,
            color: scheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}
