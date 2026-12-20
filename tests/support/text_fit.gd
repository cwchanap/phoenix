class_name TextFit
extends RefCounted
## Shared text-fit check for UI containment tests (HPA-955): a label only
## counts as fully shown when nothing hides or clips its text and the shaped
## text fits the label's content box, stylebox margins included.

static func error_for(label: Label) -> String:
    if label == null:
        return "missing label"
    if not label.is_visible_in_tree():
        return "label is hidden"
    var rendered := label.atr(label.text)
    if label.uppercase:
        rendered = rendered.to_upper()
    var rendered_chars := rendered.length()
    var visible_chars := label.get_visible_characters()
    if visible_chars >= 0 and visible_chars < rendered_chars:
        return "visible_characters %d hides %d of %d characters" % [
            visible_chars, rendered_chars - visible_chars, rendered_chars,
        ]
    if label.visible_ratio < 1.0 - 0.0001:
        return "visible_ratio %.3f hides characters" % label.visible_ratio
    if label.get_lines_skipped() > 0:
        return "lines_skipped %d hides lines" % label.get_lines_skipped()
    var box := label.get_theme_stylebox("normal")
    var insets := box.get_minimum_size() if box != null else Vector2.ZERO
    var available := Vector2(
        label.size.x - insets.x,
        label.size.y - insets.y,
    )
    if available.x <= 0.0 or available.y <= 0.0:
        return "label has no text area (%s inside %s)" % [available, label.size]
    var font := label.get_theme_font("font")
    if font == null:
        return "missing font"
    var paragraph := TextParagraph.new()
    paragraph.width = (
        available.x if label.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0
    )
    paragraph.alignment = label.horizontal_alignment
    paragraph.line_spacing = float(label.get_theme_constant("line_spacing"))
    match label.autowrap_mode:
        TextServer.AUTOWRAP_ARBITRARY:
            paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_GRAPHEME_BOUND
        TextServer.AUTOWRAP_WORD:
            paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND
        TextServer.AUTOWRAP_WORD_SMART:
            paragraph.break_flags = (
                TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
            )
        _:
            paragraph.break_flags = TextServer.BREAK_MANDATORY
    paragraph.add_string(rendered, font, label.get_theme_font_size("font_size"))
    var lines := paragraph.get_line_count()
    for index in lines:
        var line_width := paragraph.get_line_size(index).x
        if line_width > available.x + 1.0:
            return "line %d of \"%s\" needs %.1fpx width, label has %.1fpx" % [
                index, rendered, line_width, available.x,
            ]
    var needed := paragraph.get_size()
    if needed.x > available.x + 1.0:
        return "text \"%s\" needs %.1fpx width, label has %.1fpx" % [
            rendered, needed.x, available.x,
        ]
    if needed.y > available.y + 1.0:
        return "text \"%s\" needs %.1fpx height, label has %.1fpx" % [
            rendered, needed.y, available.y,
        ]
    if label.get_line_count() != lines:
        return "label shapes %d lines but wrapped text needs %d" % [
            label.get_line_count(), lines,
        ]
    if label.get_max_lines_visible() >= 0 and lines > label.get_max_lines_visible():
        return "max_lines_visible %d hides %d of %d lines" % [
            label.get_max_lines_visible(), lines - label.get_max_lines_visible(), lines,
        ]
    if label.get_visible_line_count() < lines:
        return "only %d of %d lines visible" % [label.get_visible_line_count(), lines]
    return ""

static func assert_text_fits_label(test: GutTest, label: Label, context: String) -> void:
    var error := error_for(label)
    test.assert_eq(error, "", "%s: %s" % [context, error])
