import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';

/// Right-side slide-in panel for adding nodes to the canvas.
///
/// Uses tap-to-add (no drag-and-drop).  Organised by [NodeCategory].
/// When the user taps a node entry, [onNodeSelected] is called with the
/// node's canonical idName and the category color as the accent.
class GuidedNodePanel extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final void Function(String nodeType, String label) onNodeSelected;

  const GuidedNodePanel({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.onNodeSelected,
  });

  @override
  State<GuidedNodePanel> createState() => _GuidedNodePanelState();
}

class _GuidedNodePanelState extends State<GuidedNodePanel>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<Offset> _slideAnimation;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  // Guided Builder only shows device / cloud / utilities (see
  // [NodeDisplayRegistry.guidedPaletteCategories]).
  static const _allowedCategories = NodeDisplayRegistry.guidedPaletteCategories;

  // Start with device expanded by default.
  final Set<NodeCategory> _expandedCategories = {NodeCategory.device};

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 320),
      vsync: this,
    );
    _slideAnimation =
        Tween<Offset>(begin: const Offset(1.0, 0), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Curves.easeOutCubic,
          ),
        );

    if (widget.isOpen) {
      _animationController.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(GuidedNodePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen != oldWidget.isOpen) {
      if (widget.isOpen) {
        _animationController.forward();
      } else {
        _animationController.reverse();
      }
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  List<NodeDisplayInfo> get _filteredNodes {
    if (_searchQuery.isEmpty) {
      return [];
    }
    return NodeDisplayRegistry.searchGuidedPaletteNodes(_searchQuery);
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    // Keep room for the canvas behind the overlay on small phones.
    final panelW = (screenW * 0.82).clamp(220.0, 280.0);

    return SlideTransition(
      position: _slideAnimation,
      child: Material(
        elevation: 8,
        color: ProgramTheme.cardSurface(context),
        child: SizedBox(
          width: panelW,
          height: double.infinity,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: ProgramTheme.editorPanelBorder(context),
                ),
              ),
            ),
            child: Column(
              children: [
                _buildHeader(context),
                _buildSearchBar(context),
                Expanded(
                  child: _searchQuery.isNotEmpty
                      ? _buildSearchResults(context)
                      : _buildCategoryList(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Colors.grey.withValues(alpha: 0.15)),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.add_rounded, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              GuidedUiStrings.addStepPanelTitle,
              style: AppTextStyles.emphasis(context)
                  .copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.3),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: widget.onClose,
            tooltip: GuidedUiStrings.addStepPanelClose,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: GuidedUiStrings.searchStepsHint,
          hintStyle: AppTextStyles.hint(context, fontSize: 13),
          prefixIcon: const Icon(Icons.search_rounded, size: 18),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear_rounded, size: 16),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none,
          ),
          filled: true,
          fillColor: ProgramTheme.editorSearchFill(context),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          isDense: true,
        ),
        style: AppTextStyles.input(context, fontSize: 13),
        onChanged: (v) => setState(() => _searchQuery = v),
      ),
    );
  }

  Widget _buildCategoryList(BuildContext context) {
    // Only show the 3 original categories in the Guided Builder.
    final visibleCategories = NodeCategory.values.where((cat) {
      if (!_allowedCategories.contains(cat)) {
        return false;
      }
      return NodeDisplayRegistry.getGuidedPaletteNodesByCategory(cat)
          .isNotEmpty;
    }).toList();

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: visibleCategories.length,
      itemBuilder: (context, index) {
        final cat = visibleCategories[index];
        return _CategorySection(
          category: cat,
          isExpanded: _expandedCategories.contains(cat),
          onToggle: () {
            setState(() {
              if (_expandedCategories.contains(cat)) {
                _expandedCategories.remove(cat);
              } else {
                _expandedCategories.add(cat);
              }
            });
          },
          onNodeTap: (info) {
            HapticFeedback.lightImpact();
            widget.onNodeSelected(info.idName, info.displayName);
            widget.onClose();
          },
        );
      },
    );
  }

  Widget _buildSearchResults(BuildContext context) {
    final results = _filteredNodes;
    if (results.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 32,
              color: Colors.grey.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 8),
            Text(
              GuidedUiStrings.noStepsFound,
              style: AppTextStyles.secondary(context, fontSize: 13),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: results.length,
      itemBuilder: (context, index) {
        return _NodeEntry(
          info: results[index],
          onTap: () {
            HapticFeedback.lightImpact();
            widget.onNodeSelected(
              results[index].idName,
              results[index].displayName,
            );
            widget.onClose();
          },
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Sub-widgets
// ---------------------------------------------------------------------------

class _CategorySection extends StatelessWidget {
  final NodeCategory category;
  final bool isExpanded;
  final VoidCallback onToggle;
  final void Function(NodeDisplayInfo) onNodeTap;

  const _CategorySection({
    required this.category,
    required this.isExpanded,
    required this.onToggle,
    required this.onNodeTap,
  });

  @override
  Widget build(BuildContext context) {
    final nodes = NodeDisplayRegistry.getGuidedPaletteNodesByCategory(category);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Category header
        InkWell(
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            child: Row(
              children: [
                Icon(category.icon, color: category.color, size: 14),
                const SizedBox(width: 8),
                Text(
                  category.displayName.toUpperCase(),
                  style: ProgramTheme.panelCategoryHeader(
                    context,
                    color: category.color,
                  ),
                ),
                const Spacer(),
                Icon(
                  isExpanded
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 16,
                  color: Colors.grey,
                ),
              ],
            ),
          ),
        ),

        // Node rows (animated expand)
        AnimatedCrossFade(
          crossFadeState: isExpanded
              ? CrossFadeState.showFirst
              : CrossFadeState.showSecond,
          duration: const Duration(milliseconds: 220),
          firstChild: Column(
            children: nodes.asMap().entries.map((entry) {
              return _NodeEntry(
                    info: entry.value,
                    onTap: () => onNodeTap(entry.value),
                  )
                  .animate()
                  .fadeIn(delay: (entry.key * 30).ms, duration: 200.ms)
                  .slideX(begin: 0.05, end: 0);
            }).toList(),
          ),
          secondChild: const SizedBox.shrink(),
        ),

        Divider(height: 1, color: Colors.grey.withValues(alpha: 0.12)),
      ],
    );
  }
}

class _NodeEntry extends StatelessWidget {
  final NodeDisplayInfo info;
  final VoidCallback onTap;

  const _NodeEntry({required this.info, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 16, 8),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: info.accentColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(info.icon, color: info.accentColor, size: 16),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    info.displayName,
                    style: AppTextStyles.emphasis(context, fontSize: 12),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    info.description,
                    style: AppTextStyles.secondary(
                      context,
                      fontSize: 10,
                    ).copyWith(height: 1.3),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.add_rounded, size: 16, color: info.accentColor),
          ],
        ),
      ),
    );
  }
}
