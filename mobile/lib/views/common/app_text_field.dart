import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/api_exception.dart';
import '../../core/text/app_text.dart';
import '../../core/theme/app_colors.dart';

/// A labelled text field. The label sits above the box (as in the
/// designs) and the error text appears under it.
///
/// Two kinds of error can be shown:
///  * [validator] runs on the device before the form is sent;
///  * [errorText] carries the server's message for this field
///    (`fieldErrors` of a 400 reply).
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.helper,
    this.errorText,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.inputFormatters,
    this.obscure = false,
    this.enabled = true,
    this.readOnly = false,
    this.onTap,
    this.maxLines = 1,
    this.maxLength,
    this.prefixIcon,
    this.suffix,
    this.optional = false,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? helper;
  final String? errorText;

  /// Returns the problem as a sentence for the user, or null.
  final String? Function(String? value)? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;

  /// A password: hidden, with a Show / Hide button.
  final bool obscure;
  final bool enabled;
  final bool readOnly;
  final VoidCallback? onTap;
  final int maxLines;
  final int? maxLength;
  final IconData? prefixIcon;
  final Widget? suffix;

  /// Adds "(optional)" after the label.
  final bool optional;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final label = widget.optional
        ? '${widget.label} ${context.tr('(optional)')}'
        : widget.label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The visible label is hidden from screen readers because the
        // field below announces the same words itself.
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              label,
              style: theme.labelLarge?.copyWith(color: palette.text),
            ),
          ),
        ),
        Semantics(label: label, child: _field(context)),
      ],
    );
  }

  Widget _field(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      enabled: widget.enabled,
      readOnly: widget.readOnly,
      onTap: widget.onTap,
      obscureText: widget.obscure && _hidden,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      textCapitalization: widget.textCapitalization,
      autofillHints: widget.autofillHints,
      inputFormatters: widget.inputFormatters,
      maxLines: widget.obscure ? 1 : widget.maxLines,
      maxLength: widget.maxLength,
      onChanged: widget.onChanged,
      onFieldSubmitted: widget.onSubmitted,
      forceErrorText: widget.errorText,
      validator: widget.validator == null
          ? null
          : (value) {
              final problem = widget.validator!(value);
              return problem == null ? null : context.tr(problem);
            },
      decoration: InputDecoration(
        hintText: widget.hint,
        helperText: widget.helper,
        helperMaxLines: 3,
        prefixIcon: widget.prefixIcon == null ? null : Icon(widget.prefixIcon),
        suffixIcon: widget.obscure
            ? IconButton(
                onPressed: () => setState(() => _hidden = !_hidden),
                tooltip: _hidden
                    ? context.tr('Show password')
                    : context.tr('Hide password'),
                icon: Icon(
                  _hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              )
            : widget.suffix,
      ),
    );
  }
}

/// Looks like a text field but opens a picker when tapped (a date, a
/// school). Shows the chosen value, or the hint while nothing is chosen.
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.hint,
    this.icon,
    this.errorText,
    this.optional = false,
  });

  final String label;

  /// The chosen value as text, or null when nothing is chosen yet.
  final String? value;
  final VoidCallback onTap;
  final String? hint;
  final IconData? icon;
  final String? errorText;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final text = (value ?? '').isEmpty ? null : value;
    final title = optional ? '$label ${context.tr('(optional)')}' : label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              title,
              style: theme.labelLarge?.copyWith(color: palette.text),
            ),
          ),
        ),
        Semantics(
          button: true,
          label: title,
          value: text ?? hint,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              isEmpty: text == null,
              decoration: InputDecoration(
                hintText: hint,
                errorText: errorText,
                prefixIcon: icon == null ? null : Icon(icon),
                suffixIcon: const Icon(Icons.expand_more_rounded),
              ),
              child: text == null ? null : Text(text, style: theme.bodyLarge),
            ),
          ),
        ),
      ],
    );
  }
}

/// Keeps the server's per-field messages for a form screen.
///
/// After a failed submit call [showServerErrors]; give each field
/// `errorText: fieldError('fullName')` and `onChanged: (_) =>
/// clearFieldError('fullName')` so the message goes away once the user
/// starts correcting it. [formError] holds the general message.
mixin ServerErrors<T extends StatefulWidget> on State<T> {
  Map<String, String> _fieldErrors = const {};

  /// The failure to show in a banner above the submit button, or null.
  ApiException? formError;

  String? fieldError(String name) => _fieldErrors[name];

  void showServerErrors(ApiException error) {
    setState(() {
      _fieldErrors = Map.of(error.fieldErrors);
      formError = error;
    });
  }

  void clearFieldError(String name) {
    if (!_fieldErrors.containsKey(name)) return;
    setState(() => _fieldErrors = Map.of(_fieldErrors)..remove(name));
  }

  void clearServerErrors() {
    if (_fieldErrors.isEmpty && formError == null) return;
    setState(() {
      _fieldErrors = const {};
      formError = null;
    });
  }
}
