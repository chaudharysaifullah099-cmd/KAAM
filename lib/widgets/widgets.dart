import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

export '../theme/app_theme.dart';

class KaamLogo extends StatelessWidget {
  final double size;

  const KaamLogo({super.key, this.size = 40});

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: kGreen,
        borderRadius: BorderRadius.circular(size * 0.25),
      ),
      alignment: Alignment.center,
      child: Text(
        'K',
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.6,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class AppTextField extends StatefulWidget {
  final String label;
  final String hint;
  final TextEditingController? controller;
  final bool isPassword;
  final IconData? icon;
  final TextInputType? keyboardType;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final int maxLines;
  final List<TextInputFormatter>? inputFormatters;
  final bool onlyAlphabets;
  final bool alphanumeric;
  final bool autocorrect;
  final bool enableSuggestions;
  final Iterable<String>? autofillHints;

  const AppTextField({
    super.key,
    required this.label,
    required this.hint,
    this.controller,
    this.isPassword = false,
    this.icon,
    this.keyboardType,
    this.errorText,
    this.onChanged,
    this.maxLines = 1,
    this.inputFormatters,
    this.onlyAlphabets = false,
    this.alphanumeric = false,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.autofillHints,
  });

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  bool hidden = true;

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    Widget? suffix;
    if (widget.isPassword) {
      suffix = IconButton(
        icon: Icon(
          hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          size: 18,
          color: kGrey,
        ),
        onPressed: () => setState(() => hidden = !hidden),
      );
    } else if (widget.icon != null) {
      suffix = Icon(widget.icon, size: 18, color: kGrey);
    }

    List<TextInputFormatter> formatters = widget.inputFormatters ?? [];
    if (widget.onlyAlphabets && !widget.isPassword) {
      formatters = [
        FilteringTextInputFormatter.allow(RegExp(r"[a-zA-Z\s'-]")),
        ...formatters,
      ];
    }
    if (widget.alphanumeric && !widget.isPassword) {
      formatters = [
        FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]')),
        ...formatters,
      ];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: TextStyle(
              fontSize: 12, fontWeight: FontWeight.w500, color: kDark),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: widget.controller,
          obscureText: widget.isPassword && hidden,
          maxLines: widget.isPassword ? 1 : widget.maxLines,
          keyboardType: widget.keyboardType,
          onChanged: widget.onChanged,
          inputFormatters: formatters.isEmpty ? null : formatters,
          autocorrect: widget.autocorrect,
          enableSuggestions: widget.enableSuggestions,
          autofillHints: widget.autofillHints,
          style: TextStyle(fontSize: 13, color: kDark),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: TextStyle(fontSize: 13, color: kGrey),
            suffixIcon: suffix,
            errorText: widget.errorText,
            errorStyle: const TextStyle(fontSize: 11, color: Color(0xFFD64545)),
            isDense: true,
            contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: kBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: kGreen),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFD64545)),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFD64545)),
            ),
          ),
        ),
      ],
    );
  }
}

class PrimaryButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;

  const PrimaryButton({super.key, required this.text, this.onPressed});

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: kGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class OutlineGreenButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;

  const OutlineGreenButton({super.key, required this.text, this.onPressed});

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: kGreen,
          side: const BorderSide(color: kGreen),
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class BottomLink extends StatelessWidget {
  final String text;
  final String link;
  final VoidCallback onTap;

  const BottomLink({
    super.key,
    required this.text,
    required this.link,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 20),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            Text(text, style: TextStyle(fontSize: 12, color: kGrey)),
            GestureDetector(
              onTap: onTap,
              child: Text(
                link,
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: kGreen),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ResponsiveWrapper extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final double minHeight;

  const ResponsiveWrapper({
    super.key,
    required this.child,
    this.maxWidth = 450,
    this.minHeight = 0,
  });

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final width = MediaQuery.of(context).size.width;
    final padding = width < 360 ? 16.0 : 24.0;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, minHeight: minHeight),
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: child,
        ),
      ),
    );
  }
}

class SmallButton extends StatelessWidget {
  final String text;
  final bool filled;
  final VoidCallback? onPressed;

  const SmallButton({
    super.key,
    required this.text,
    this.filled = false,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final shape =
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
    const padding = EdgeInsets.symmetric(horizontal: 14);
    const textStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w600);

    Widget label(String value) => Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          softWrap: false,
          style: textStyle,
        );

    return SizedBox(
      height: 34,
      child: filled
          ? ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: kGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: padding,
          shape: shape,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
        ),
        child: label(text),
      )
          : OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: kGreen,
          side: const BorderSide(color: kGreen),
          padding: padding,
          shape: shape,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
        ),
        child: label(text),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  // 'Open', 'In Progress' or 'Completed'
  final String status;

  const StatusBadge({super.key, required this.status});

  String get _label {
    switch (status) {
      case 'CompletionRequested':
        return 'Completion Requested';
      case 'In Progress':
        return 'In Progress';
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    Color bg = kLightGreen;
    Color fg = kGreen;

    if (status == 'In Progress' || status == 'Pending') {
      bg = const Color(0xFFFFF1DC);
      fg = const Color(0xFFC77700);
    } else if (status == 'CompletionRequested' || status == 'Assigned') {
      bg = const Color(0xFFE8F1FF);
      fg = const Color(0xFF2F6FDB);
    } else if (status == 'Cancelled' || status == 'Rejected') {
      bg = const Color(0xFFFDECEC);
      fg = const Color(0xFFD9534F);
    } else if (status == 'Completed' || status == 'Withdrawn') {
      bg = const Color(0xFFEEF1F4);
      fg = const Color(0xFF5B6B78);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        _label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        softWrap: false,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onSeeAll;

  const SectionHeader({super.key, required this.title, this.onSeeAll});

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: kDark),
          ),
        ),
        if (onSeeAll != null) ...[
          const SizedBox(width: 12),
          GestureDetector(
            onTap: onSeeAll,
            child: const Text(
              'See all',
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600, color: kGreen),
            ),
          ),
        ],
      ],
    );
  }
}

AppBar kaamAppBar(
    String title, {
      List<Widget>? actions,
      Widget? titleWidget,
    }) {
  return AppBar(
    backgroundColor: kSurface,
    foregroundColor: kDark,
    elevation: 0,
    scrolledUnderElevation: 0,
    centerTitle: false,
    titleSpacing: 0,
    title: titleWidget ??
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontSize: 16, fontWeight: FontWeight.w700, color: kDark),
        ),
    actions: actions,
  );
}

class SearchBox extends StatefulWidget {
  final String hint;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  const SearchBox({
    super.key,
    this.hint = 'What task do you need help with?',
    this.controller,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  TextEditingController? _internalController;
  bool _ownsController = false;

  TextEditingController get _effectiveController {
    if (widget.controller != null) {
      return widget.controller!;
    }
    if (_internalController == null) {
      _internalController = TextEditingController();
      _ownsController = true;
    }
    return _internalController!;
  }

  @override
  void dispose() {
    if (_ownsController) {
      _internalController?.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return TextField(
      controller: _effectiveController,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      textInputAction: TextInputAction.search,
      style: TextStyle(fontSize: 13, color: kDark),
      decoration: InputDecoration(
        hintText: widget.hint,
        hintStyle: TextStyle(fontSize: 13, color: kGrey),
        prefixIcon: Icon(Icons.search, size: 20, color: kGrey),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: kBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: kGreen),
        ),
      ),
    );
  }
}

void showAppToast(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message, style: TextStyle(fontSize: 13, color: kDark)),
      behavior: SnackBarBehavior.floating,
      backgroundColor: kCard,
      duration: const Duration(seconds: 2),
    ),
  );
}

Future<void> showAppAlert(
  BuildContext context, {
  required String title,
  required String message,
  String confirmText = 'OK',
  VoidCallback? onConfirm,
}) async {
  if (!context.mounted) return;
  await showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(dialogContext);
            onConfirm?.call();
          },
          child: Text(confirmText),
        ),
      ],
    ),
  );
}

class SelectChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const SelectChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? kLightGreen : kCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? kGreen : kBorder),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: selected ? kGreen : kDark,
          ),
        ),
      ),
    );
  }
}

class MenuTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool danger;

  const MenuTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final color = danger ? const Color(0xFFD64545) : kGreen;
    final bg = danger ? const Color(0xFFFDECEC) : kLightGreen;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: danger ? color : kDark,
                ),
              ),
            ),
            trailing ?? Icon(Icons.chevron_right, size: 20, color: kGrey),
          ],
        ),
      ),
    );
  }
}

/// Reusable verified worker badge shown only when server-authoritative approval is true.
class VerifiedBadge extends StatelessWidget {
  final bool compact;
  final String label;

  const VerifiedBadge({
    super.key,
    this.compact = false,
    this.label = 'Verified',
  });

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    if (compact) {
      return Tooltip(
        message: label,
        child: const Icon(Icons.verified, size: 16, color: kGreen),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: kGreen.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kGreen.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.verified, size: 13, color: kGreen),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: kGreen,
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows a network profile picture when available, otherwise falls back to initials.
class UserAvatar extends StatelessWidget {
  final String imageUrl;
  final String initials;
  final double radius;
  final bool showOnlineDot;
  final bool isOnline;

  const UserAvatar({
    super.key,
    required this.imageUrl,
    required this.initials,
    this.radius = 20,
    this.showOnlineDot = false,
    this.isOnline = false,
  });

  @override
  Widget build(BuildContext context) {
    final trimmed = imageUrl.trim();
    final hasImage = trimmed.startsWith('https://') || trimmed.startsWith('http://');
    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: kGreen,
      backgroundImage: hasImage ? NetworkImage(trimmed) : null,
      child: hasImage
          ? null
          : Text(
              initials.isEmpty ? 'K' : initials,
              style: TextStyle(
                fontSize: radius * 0.58,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
    );
    if (!showOnlineDot) return avatar;
    final dotSize = radius * 0.48;
    return SizedBox(
      width: radius * 2,
      height: radius * 2,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: dotSize,
              height: dotSize,
              decoration: BoxDecoration(
                color: isOnline ? const Color(0xFF22C55E) : kGrey,
                shape: BoxShape.circle,
                border: Border.all(color: kSurface, width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}