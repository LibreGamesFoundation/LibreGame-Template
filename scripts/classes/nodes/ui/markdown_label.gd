@tool
class_name MarkdownLabel
extends RichTextLabel
## A RichTextLabel that renders Markdown.
##
## Set [member markdown_text] in the Inspector or from code, and the label
## converts it to BBCode automatically.
## [br][br]
## Supported syntax: headings (h1-h6), bold, italic, bold italic,
## strikethrough, inline code, fenced code blocks, blockquotes, bullet lists,
## numbered lists, task lists, horizontal rules, links, autolinks, images and
## backslash escapes. Literal square brackets in the text are escaped, so they
## are never read as BBCode.

## Emitted when a link is clicked. Web and mailto links are also opened in the
## browser when [member open_links_in_browser] is [code]true[/code].
signal link_clicked(url: String)

const DEFAULT_HEADING_SIZE := 16
const RULE_LENGTH := 40
const LIST_INDENT := "    "
const SPACES_PER_LIST_LEVEL := 2.0

const TOKEN_START := "\u0002"
const TOKEN_END := "\u0003"
const BRACKET_MARKER := "\u0001"

# Block-level patterns.
const HEADING_PATTERN := "^(#{1,6})\\s+(.*?)\\s*#*\\s*$"
const RULE_PATTERN := "^\\s*([-*_])(\\s*\\1){2,}\\s*$"
const QUOTE_PATTERN := "^\\s*>\\s?(.*)$"
const BULLET_LIST_PATTERN := "^(\\s*)[-*+]\\s+(.*)$"
const NUMBERED_LIST_PATTERN := "^(\\s*)(\\d+)[.)]\\s+(.*)$"

# Inline patterns.
const ESCAPE_PATTERN := "\\\\([\\\\`*_{}\\[\\]()#+\\-.!~|>])"
const CODE_PATTERN := "`([^`]+)`"
const IMAGE_PATTERN := "!\\[([^\\]]*)\\]\\(([^)\\s]+)(?:\\s+\"[^\"]*\")?\\)"
const LINK_PATTERN := "\\[([^\\]]+)\\]\\(([^)\\s]+)(?:\\s+\"[^\"]*\")?\\)"
const AUTOLINK_PATTERN := "<((?:https?|mailto):[^>\\s]+)>"
const BOLD_ITALIC_STAR_PATTERN := "\\*\\*\\*(?!\\s)(.+?)(?<!\\s)\\*\\*\\*"
const BOLD_ITALIC_UNDERSCORE_PATTERN := (
		"(?<![A-Za-z0-9_])___(?!\\s)(.+?)(?<!\\s)___(?![A-Za-z0-9_])"
)
const BOLD_STAR_PATTERN := "\\*\\*(?!\\s)(.+?)(?<!\\s)\\*\\*"
const BOLD_UNDERSCORE_PATTERN := "(?<![A-Za-z0-9_])__(?!\\s)(.+?)(?<!\\s)__(?![A-Za-z0-9_])"
const ITALIC_STAR_PATTERN := "\\*(?!\\s)(.+?)(?<!\\s)\\*"
const ITALIC_UNDERSCORE_PATTERN := "(?<![A-Za-z0-9_])_(?!\\s)(.+?)(?<!\\s)_(?![A-Za-z0-9_])"
const STRIKETHROUGH_PATTERN := "~~(?!\\s)(.+?)(?<!\\s)~~"

## The Markdown source to display.
@export_multiline var markdown_text: String = "":
	set(value):
		markdown_text = value
		_render()

@export_group("Style")
## Font sizes for heading levels 1 to 6.
@export var heading_sizes: Array[int] = [32, 28, 24, 20, 18, 16]:
	set(value):
		heading_sizes = value
		_render()
@export var link_color := Color("4ea1ff"):
	set(value):
		link_color = value
		_render()
@export var code_color := Color("e6db74"):
	set(value):
		code_color = value
		_render()
@export var code_background_color := Color(0.0, 0.0, 0.0, 0.35):
	set(value):
		code_background_color = value
		_render()
@export var quote_color := Color(0.7, 0.7, 0.7):
	set(value):
		quote_color = value
		_render()
@export var rule_color := Color(0.5, 0.5, 0.5):
	set(value):
		rule_color = value
		_render()

@export_group("Behavior")
## Opens http, https and mailto links in the system browser when clicked.
@export var open_links_in_browser := true

var _heading_regex := RegEx.create_from_string(HEADING_PATTERN)
var _rule_regex := RegEx.create_from_string(RULE_PATTERN)
var _quote_regex := RegEx.create_from_string(QUOTE_PATTERN)
var _bullet_list_regex := RegEx.create_from_string(BULLET_LIST_PATTERN)
var _numbered_list_regex := RegEx.create_from_string(NUMBERED_LIST_PATTERN)

var _escape_regex := RegEx.create_from_string(ESCAPE_PATTERN)
var _code_regex := RegEx.create_from_string(CODE_PATTERN)
var _image_regex := RegEx.create_from_string(IMAGE_PATTERN)
var _link_regex := RegEx.create_from_string(LINK_PATTERN)
var _autolink_regex := RegEx.create_from_string(AUTOLINK_PATTERN)
var _bold_italic_star_regex := RegEx.create_from_string(BOLD_ITALIC_STAR_PATTERN)
var _bold_italic_underscore_regex := RegEx.create_from_string(BOLD_ITALIC_UNDERSCORE_PATTERN)
var _bold_star_regex := RegEx.create_from_string(BOLD_STAR_PATTERN)
var _bold_underscore_regex := RegEx.create_from_string(BOLD_UNDERSCORE_PATTERN)
var _italic_star_regex := RegEx.create_from_string(ITALIC_STAR_PATTERN)
var _italic_underscore_regex := RegEx.create_from_string(ITALIC_UNDERSCORE_PATTERN)
var _strikethrough_regex := RegEx.create_from_string(STRIKETHROUGH_PATTERN)


func _ready() -> void:
	bbcode_enabled = true
	if not meta_clicked.is_connected(_on_meta_clicked):
		meta_clicked.connect(_on_meta_clicked)
	_render()


## Converts a Markdown string to BBCode that a RichTextLabel can display.
func markdown_to_bbcode(markdown: String) -> String:
	var lines := markdown.replace("\r\n", "\n").split("\n")
	var output_lines := PackedStringArray()
	var is_in_code_block := false
	var code_lines := PackedStringArray()

	for line in lines:
		if line.strip_edges().begins_with("```"):
			if is_in_code_block:
				output_lines.append(_format_code_block(code_lines))
				code_lines.clear()
			is_in_code_block = not is_in_code_block
			continue

		if is_in_code_block:
			code_lines.append(line)
		else:
			output_lines.append(_parse_line(line))

	# Render an unclosed code fence instead of dropping its contents.
	if is_in_code_block:
		output_lines.append(_format_code_block(code_lines))

	return "\n".join(output_lines)


func _render() -> void:
	bbcode_enabled = true
	text = markdown_to_bbcode(markdown_text)


func _parse_line(line: String) -> String:
	if line.strip_edges().is_empty():
		return ""

	var heading_match := _heading_regex.search(line)
	if heading_match:
		return _format_heading(heading_match)

	if _rule_regex.search(line):
		var rule := "─".repeat(RULE_LENGTH)
		return "[center][color=%s]%s[/color][/center]" % [_to_hex(rule_color), rule]

	var quote_match := _quote_regex.search(line)
	if quote_match:
		var quote_text := _parse_inline(quote_match.get_string(1))
		return "[indent][color=%s][i]%s[/i][/color][/indent]" % [_to_hex(quote_color), quote_text]

	var bullet_match := _bullet_list_regex.search(line)
	if bullet_match:
		return _format_bullet_item(bullet_match)

	var numbered_match := _numbered_list_regex.search(line)
	if numbered_match:
		var indent := _get_list_indent(numbered_match.get_string(1))
		var number := numbered_match.get_string(2)
		var item_text := _parse_inline(numbered_match.get_string(3))
		return "%s%s. %s" % [indent, number, item_text]

	return _parse_inline(line)


func _parse_inline(source: String) -> String:
	# Swap out parts whose contents must not be touched by later passes for
	# placeholder tokens, then put them back at the end.
	var tokens: Array[String] = []
	var result := source

	result = _stash_matches(result, _escape_regex, tokens, _format_escaped_character)
	result = _stash_matches(result, _code_regex, tokens, _format_inline_code)
	result = _stash_matches(result, _image_regex, tokens, _format_image)
	result = _stash_matches(result, _link_regex, tokens, _format_link)
	result = _stash_matches(result, _autolink_regex, tokens, _format_autolink)

	result = _escape_bbcode(result)

	# Longest delimiters first, so "***" isn't read as "**" plus "*".
	result = _bold_italic_star_regex.sub(result, "[b][i]$1[/i][/b]", true)
	result = _bold_italic_underscore_regex.sub(result, "[b][i]$1[/i][/b]", true)
	result = _bold_star_regex.sub(result, "[b]$1[/b]", true)
	result = _bold_underscore_regex.sub(result, "[b]$1[/b]", true)
	result = _italic_star_regex.sub(result, "[i]$1[/i]", true)
	result = _italic_underscore_regex.sub(result, "[i]$1[/i]", true)
	result = _strikethrough_regex.sub(result, "[s]$1[/s]", true)

	for token_index in tokens.size():
		result = result.replace(_make_token(token_index), tokens[token_index])
	return result


func _stash_matches(
		source: String,
		regex: RegEx,
		tokens: Array[String],
		formatter: Callable,
) -> String:
	var result := source
	var matches := regex.search_all(source)
	# Replace from the end so the positions of earlier matches stay valid.
	for match_index in range(matches.size() - 1, -1, -1):
		var regex_match: RegExMatch = matches[match_index]
		tokens.append(formatter.call(regex_match))
		var token := _make_token(tokens.size() - 1)
		var before := result.substr(0, regex_match.get_start())
		var after := result.substr(regex_match.get_end())
		result = before + token + after
	return result


func _make_token(token_index: int) -> String:
	return "%s%d%s" % [TOKEN_START, token_index, TOKEN_END]


func _format_heading(heading_match: RegExMatch) -> String:
	var level := heading_match.get_string(1).length()
	var font_size := DEFAULT_HEADING_SIZE
	if heading_sizes.size() >= level:
		font_size = heading_sizes[level - 1]
	var heading_text := _parse_inline(heading_match.get_string(2))
	return "[font_size=%d][b]%s[/b][/font_size]" % [font_size, heading_text]


func _format_bullet_item(bullet_match: RegExMatch) -> String:
	var indent := _get_list_indent(bullet_match.get_string(1))
	var item_text := bullet_match.get_string(2)
	var bullet := "•"

	if item_text.begins_with("[ ] "):
		bullet = "☐"
		item_text = item_text.substr(4)
	elif item_text.begins_with("[x] ") or item_text.begins_with("[X] "):
		bullet = "☑"
		item_text = item_text.substr(4)

	return "%s%s %s" % [indent, bullet, _parse_inline(item_text)]


func _format_code_block(code_lines: PackedStringArray) -> String:
	return _format_code(_escape_bbcode("\n".join(code_lines)))


func _format_code(escaped_code: String) -> String:
	var background := _to_hex(code_background_color)
	var foreground := _to_hex(code_color)
	return "[bgcolor=%s][color=%s][code]%s[/code][/color][/bgcolor]" % [
		background,
		foreground,
		escaped_code,
	]


func _format_escaped_character(regex_match: RegExMatch) -> String:
	return _escape_bbcode(regex_match.get_string(1))


func _format_inline_code(regex_match: RegExMatch) -> String:
	return _format_code(_escape_bbcode(regex_match.get_string(1)))


func _format_image(regex_match: RegExMatch) -> String:
	return "[img]%s[/img]" % _make_url_safe(regex_match.get_string(2))


func _format_link(regex_match: RegExMatch) -> String:
	var url := _make_url_safe(regex_match.get_string(2))
	var link_text := _parse_inline(regex_match.get_string(1))
	return "[url=%s][color=%s]%s[/color][/url]" % [url, _to_hex(link_color), link_text]


func _format_autolink(regex_match: RegExMatch) -> String:
	var url := _make_url_safe(regex_match.get_string(1))
	var link_text := _escape_bbcode(regex_match.get_string(1))
	return "[url=%s][color=%s]%s[/color][/url]" % [url, _to_hex(link_color), link_text]


func _get_list_indent(leading_whitespace: String) -> String:
	var space_count := leading_whitespace.replace("\t", LIST_INDENT).length()
	var level := floori(space_count / SPACES_PER_LIST_LEVEL)
	return LIST_INDENT.repeat(level)


func _escape_bbcode(source: String) -> String:
	# A temporary marker stops the "]" in "[lb]" from being escaped again.
	return (
			source.replace("[", BRACKET_MARKER)
			.replace("]", "[rb]")
			.replace(BRACKET_MARKER, "[lb]")
	)


func _make_url_safe(url: String) -> String:
	return url.replace("[", "%5B").replace("]", "%5D")


func _to_hex(color: Color) -> String:
	return "#" + color.to_html(color.a < 1.0)


func _is_external_url(url: String) -> bool:
	return url.begins_with("http://") or url.begins_with("https://") or url.begins_with("mailto:")


func _on_meta_clicked(meta: Variant) -> void:
	var url := str(meta)
	link_clicked.emit(url)
	if open_links_in_browser and not Engine.is_editor_hint() and _is_external_url(url):
		OS.shell_open(url)
