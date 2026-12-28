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
      Reduced XML files are written under <out-dir>.

  targets <base-ref>
      For the nightly run. Prints every mutation XML (at HEAD) whose XML or
      listed source files changed between <base-ref> and HEAD.

  shards <base-ref> <max-mutations>
      Like targets, but groups the XML files into shards. Prints one shard
      per line (XML paths split by spaces). Each shard holds about
      <max-mutations> mutations or fewer, so one Codemagic build stays
      under its time limit. The count is an estimate: rule matches in the
      listed source files times the <mutation> children. A single XML that
      is larger than the limit gets its own shard.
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
    """Return the file text at ref, or None when it does not exist there."""
    result = subprocess.run(
        ["git", "show", f"{ref}:{path}"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
    )
    if result.returncode != 0:
        return None
    return result.stdout.decode("utf-8")


COMMENT = re.compile(r"<!--.*?-->", re.DOTALL)


def parse_xml(text):
    """Parse a mutation XML. Comments are removed first: some of our files
    have "--" inside a comment, which mutation_test accepts but strict XML
    parsers do not."""
    return ET.fromstring(COMMENT.sub("", text))


def parse_xml_file(path):
    with open(path, encoding="utf-8") as handle:
        return parse_xml(handle.read())


def canonical(element):
    """A text form of an element that ignores comments, layout and attribute order."""
    attrs = ",".join(f"{k}={v!r}" for k, v in sorted(element.attrib.items()))
    text = (element.text or "").strip()
    children = "".join(canonical(child) for child in element)
    return f"<{element.tag} {attrs}>{text}{children}</{element.tag}>"


def rules_of(root):
    rules = root.find("rules")
    if rules is None:
        return []
    return [child for child in rules if child.tag in RULE_TAGS]


def files_of(root):
    files = root.find("files")
    if files is None:
        return []
    return [child for child in files if child.tag == "file"]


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
        base = parse_xml(base_text)
    except (OSError, ET.ParseError) as error:
        log(f"  {xml_path}: cannot compare ({error}), all rules run")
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


def estimate_mutations(xml_path):
    """About how many mutations mutation_test makes for one XML."""
    try:
        root = parse_xml_file(xml_path)
    except ET.ParseError:
        return 1
    sources = []
    for element in files_of(root):
        path = (element.text or "").strip()
        if os.path.isfile(path):
            with open(path, encoding="utf-8", errors="replace") as handle:
                sources.append(handle.read())
    total = 0
    for rule in rules_of(root):
        replacements = max(1, len(rule.findall("mutation")) + (1 if "text" in rule.attrib else 0))
        for text in sources:
            if rule.tag == "literal":
                hits = text.count(rule.attrib.get("text", "\0"))
            else:
                flags = re.DOTALL if rule.attrib.get("dotAll") == "true" else 0
                try:
                    hits = len(re.findall(rule.attrib.get("pattern", ""), text, flags))
                except re.error:
                    hits = 1
            total += hits * replacements
    return max(total, 1)


def command_shards(base_ref, max_mutations):
    weighted = sorted(
        ((estimate_mutations(x), x) for x in changed_targets(base_ref)),
        reverse=True,
    )
    shards = []
    for weight, xml_path in weighted:
        for shard in shards:
            if shard[0] + weight <= max_mutations:
                shard[0] += weight
                shard[1].append(xml_path)
                break
        else:
            shards.append([weight, [xml_path]])
    for weight, paths in shards:
        log(f"  shard: about {weight} mutations in {len(paths)} file(s)")
        print(" ".join(sorted(paths)))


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
        except ET.ParseError:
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
    if len(argv) == 4 and argv[1] == "shards":
        command_shards(argv[2], int(argv[3]))
        return 0
    if len(argv) == 3 and argv[1] == "targets":
        command_targets(argv[2])
        return 0
    log(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
