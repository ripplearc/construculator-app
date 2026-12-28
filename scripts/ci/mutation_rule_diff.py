#!/usr/bin/env python3
"""Plan which mutation rules to run.

Two commands:

  plan <base-ref> <out-dir> <xml>...
      For a pull request. Compares each mutation XML with the same file at
      <base-ref>. Prints one path per line on stdout: the XML files that
      mutation_test must run. Messages go to stderr.
      - A new XML runs in full.
      - Only rules that were added or changed run. A rule is unchanged when
        the same rule (same tag, attributes and <mutation> children) is in
        the base file.
      - A <file> that is new in <files> runs with every rule.
      - If anything outside <rules> and <files> changed (commands, exclude,
        threshold, directories), or a file cannot be read or parsed, the XML
        runs in full. This is the safe default.
      - If the XML has a layout this script does not understand (more than
        one <rules> or <files>, a nested one, or an unknown element inside
        them), the XML runs in full. mutation_test reads these elements at
        any depth, so a rule there must not be skipped.
      Reduced XML files are written under <out-dir>.

  targets <base-ref>
      Prints every mutation XML (at HEAD) whose XML or listed source files
      changed between <base-ref> and HEAD. A pull request run uses it to
      list the XML files that do not run there.
"""

import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

MUTATION_DIRS = ("test/features", "test/libraries", "test/app", "test/tools")
RULE_TAGS = ("regex", "literal")


def log(message):
    print(message, file=sys.stderr)


def git_show(ref, path):
    """Return the file bytes at ref, or None when it does not exist there."""
    result = subprocess.run(
        ["git", "show", f"{ref}:{path}"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
    )
    if result.returncode != 0:
        return None
    return result.stdout


COMMENT = re.compile(r"<!--.*?-->", re.DOTALL)


ATTRIBUTE_WHITESPACE = {"\n": "&#10;", "\t": "&#9;", "\r": "&#13;"}


def keep_attribute_whitespace(text):
    """Write line breaks and tabs inside attribute values as character
    references. A strict XML parser turns a raw line break in an attribute
    into a space. mutation_test keeps it. Without this, a multi-line
    pattern or mutation text would change in the reduced XML."""
    out = []
    in_tag = False
    quote = None
    for char in text:
        if quote:
            if char == quote:
                quote = None
            elif char in ATTRIBUTE_WHITESPACE:
                char = ATTRIBUTE_WHITESPACE[char]
        elif in_tag:
            if char in "\"'":
                quote = char
            elif char == ">":
                in_tag = False
        elif char == "<":
            in_tag = True
        out.append(char)
    return "".join(out)


def parse_xml(text):
    """Parse a mutation XML. Comments are removed first: some of our files
    have "--" inside a comment, which mutation_test accepts but strict XML
    parsers do not."""
    return ET.fromstring(keep_attribute_whitespace(COMMENT.sub("", text)))


def parse_xml_file(path):
    with open(path, encoding="utf-8") as handle:
        return parse_xml(handle.read())


def layout_problem(root):
    """Return why the layout is unusual, or None when this script understands it.

    The script understands one <mutations> root with at most one <rules> and
    one <files>, both direct children of the root, where <rules> holds only
    <regex> and <literal>, and <files> holds only <file>. mutation_test reads
    <rules>, <files>, <regex>, <literal> and <file> at any depth. Any other
    layout runs the whole XML.
    """
    if root.tag != "mutations":
        return f"root element is <{root.tag}>"
    if any(e is not root and e.tag == "mutations" for e in root.iter()):
        return "nested <mutations>"
    direct = list(root)
    for tag, allowed in (("rules", RULE_TAGS), ("files", ("file",))):
        found = list(root.iter(tag))
        if len(found) > 1:
            return f"more than one <{tag}>"
        if found and found[0] not in direct:
            return f"<{tag}> is not a direct child of <mutations>"
        for block in found:
            for child in block:
                if child.tag not in allowed:
                    return f"<{child.tag}> inside <{tag}>"
    # A rule or a file outside <rules>, <files> and <exclude>.
    parent_of = {child: parent for parent in root.iter() for child in parent}
    for element in root.iter():
        if element.tag in RULE_TAGS + ("file",):
            parent = parent_of.get(element)
            if parent is None or parent.tag not in ("rules", "files", "exclude"):
                return f"<{element.tag}> outside <rules>, <files> and <exclude>"
    return None


def canonical(element):
    """A text form of an element that ignores comments, layout and attribute order."""
    attrs = ",".join(f"{k}={v!r}" for k, v in sorted(element.attrib.items()))
    text = (element.text or "").strip()
    children = "".join(canonical(child) for child in element)
    return f"<{element.tag} {attrs}>{text}{children}</{element.tag}>"


def rules_of(root):
    """Every rule in every <rules> element, at any depth, as mutation_test reads them."""
    return [
        element
        for rules in root.iter("rules")
        for element in rules.iter()
        if element.tag in RULE_TAGS
    ]


def files_of(root):
    """Every <file> in every <files> element, at any depth, as mutation_test reads them."""
    return [element for files in root.iter("files") for element in files.iter("file")]


def settings_of(root):
    """Everything except <rules> and <files>, as one text."""
    parts = [f"version={root.attrib.get('version')!r}"]
    for child in root:
        if child.tag in ("rules", "files"):
            continue
        parts.append(canonical(child))
    return "".join(parts)


def write_xml(root, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    ET.ElementTree(root).write(path, encoding="UTF-8", xml_declaration=True)


def reduced_copy(root, keep_rules, keep_files):
    """A copy of root with only the given rule and file elements."""
    copy = ET.fromstring(ET.tostring(root))
    keep_rules = {canonical(r) for r in keep_rules}
    keep_files = {canonical(f) for f in keep_files}
    rules = copy.find("rules")
    if rules is not None:
        for child in list(rules):
            if child.tag in RULE_TAGS and canonical(child) not in keep_rules:
                rules.remove(child)
    files = copy.find("files")
    if files is not None:
        for child in list(files):
            if child.tag == "file" and canonical(child) not in keep_files:
                files.remove(child)
    return copy


def plan_one(base_ref, out_dir, xml_path):
    """Return the list of XML paths to run for one changed XML."""
    base_text = git_show(base_ref, xml_path)
    if base_text is None:
        log(f"  {xml_path}: new file, all rules run")
        return [xml_path]
    try:
        head = parse_xml_file(xml_path)
        base = parse_xml(base_text.decode("utf-8"))
    except (OSError, ET.ParseError, UnicodeDecodeError) as error:
        log(f"  {xml_path}: cannot compare ({error}), all rules run")
        return [xml_path]

    for name, root in (("this branch", head), ("the base", base)):
        problem = layout_problem(root)
        if problem:
            log(f"  {xml_path}: unusual layout on {name} ({problem}), all rules run")
            return [xml_path]

    if settings_of(head) != settings_of(base):
        log(f"  {xml_path}: commands, exclude or threshold changed, all rules run")
        return [xml_path]

    head_rules = rules_of(head)
    base_rule_keys = {canonical(r) for r in rules_of(base)}
    changed_rules = [r for r in head_rules if canonical(r) not in base_rule_keys]

    base_file_keys = {canonical(f) for f in files_of(base)}
    old_files = [f for f in files_of(head) if canonical(f) in base_file_keys]
    new_files = [f for f in files_of(head) if canonical(f) not in base_file_keys]

    skipped = len(head_rules) - len(changed_rules)
    log(
        f"  {xml_path}: {len(changed_rules)} of {len(head_rules)} rules run, "
        f"{skipped} unchanged rules skipped"
        + (f"; {len(new_files)} new source file(s) run with all rules" if new_files else "")
    )

    stem = os.path.splitext(xml_path)[0]
    outputs = []
    if changed_rules and old_files:
        path = os.path.join(out_dir, stem + ".changed-rules.xml")
        write_xml(reduced_copy(head, changed_rules, old_files), path)
        outputs.append(path)
    if new_files and head_rules:
        path = os.path.join(out_dir, stem + ".new-files.xml")
        write_xml(reduced_copy(head, head_rules, new_files), path)
        outputs.append(path)
    return outputs


def command_plan(base_ref, out_dir, xml_paths):
    for xml_path in xml_paths:
        for path in plan_one(base_ref, out_dir, xml_path):
            print(path)


def pattern_matches(pattern, path):
    """Match a mutation_test <file> path, which may use * and **."""
    pattern = pattern.strip()
    if pattern.startswith("./"):
        pattern = pattern[2:]
    if "*" not in pattern and "?" not in pattern:
        return pattern == path
    regex = ""
    i = 0
    while i < len(pattern):
        if pattern.startswith("**", i):
            regex += ".*"
            i += 2
        elif pattern[i] == "*":
            regex += "[^/]*"
            i += 1
        elif pattern[i] == "?":
            regex += "[^/]"
            i += 1
        else:
            regex += re.escape(pattern[i])
            i += 1
    return re.fullmatch(regex, path) is not None


def all_mutation_xmls():
    found = []
    for top in MUTATION_DIRS:
        for dirpath, _, filenames in os.walk(top):
            if os.path.basename(dirpath) != "mutations":
                continue
            for name in filenames:
                if name.endswith(".xml"):
                    found.append(os.path.join(dirpath, name))
    return sorted(found)


def command_targets(base_ref):
    for xml_path in changed_targets(base_ref):
        print(xml_path)


def changed_targets(base_ref):
    found = []
    diff = subprocess.run(
        ["git", "diff", "--name-only", base_ref, "HEAD"],
        check=True,
        stdout=subprocess.PIPE,
    )
    changed = [line for line in diff.stdout.decode("utf-8").splitlines() if line]
    changed_set = set(changed)
    for xml_path in all_mutation_xmls():
        if xml_path in changed_set:
            found.append(xml_path)
            continue
        try:
            root = parse_xml_file(xml_path)
        except (OSError, ET.ParseError, UnicodeDecodeError):
            # mutation_test will report the broken file. Run it so it is seen.
            found.append(xml_path)
            continue
        patterns = [(f.text or "") for f in files_of(root)]
        directories_element = root.find("directories")
        directories = [
            (d.text or "").strip().rstrip("/") + "/"
            for d in (directories_element if directories_element is not None else [])
            if d.tag == "directory"
        ]
        hit = any(
            pattern_matches(p, c) for p in patterns for c in changed
        ) or any(c.startswith(d) for d in directories for c in changed)
        if hit:
            found.append(xml_path)
    return found


def main(argv):
    if len(argv) >= 4 and argv[1] == "plan":
        command_plan(argv[2], argv[3], argv[4:])
        return 0
    if len(argv) == 3 and argv[1] == "targets":
        command_targets(argv[2])
        return 0
    log(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
