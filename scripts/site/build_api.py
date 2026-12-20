#!/usr/bin/env python3
"""Make the API reference of the core for the page /developers/api/.

    python3 scripts/site/build_api.py          write web/home/developers/api/index.html
    python3 scripts/site/build_api.py --check  fail if that file is not up to date (CI uses this)

There is one reference for all languages. The text, the defaults, and the errors come from the doc
comments of the public C++ headers. The names and the signatures of the other languages come from
the source of each binding, not from a rule for names:

- C++: core/src/almucantar/*.hpp (the regular form of core/AGENTS.md: "///" before, "///<" after)
- Python: core/python/src/module.cpp (the types come from the C++ function that it binds)
- JavaScript: core/wasm/js/index.d.ts
- Kotlin: Almucantar.kt, Lines.kt, and Types.kt of core/android
- Swift: core/apple/swift/Sources/Almucantar/*.swift

The parsers are small and strict. A declaration or a comment that a parser does not understand is
an error, and so is a name of a binding that has no C++ partner and is not in EXTRAS. A C++ name
that a binding does not have is not an error: the page says "Not in this binding", and the script
prints it.

The script needs only the standard library, and prettier from web/node_modules ("npm ci" in web/),
because the checked-in page must pass "npm run format:check".
"""

import argparse
import ast
import dataclasses
import html
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
HEADERS = "core/src/almucantar"
PYTHON = "core/python/src/module.cpp"
JS = "core/wasm/js/index.d.ts"
KOTLIN = [
    "core/android/src/main/kotlin/at/stefl/almucantar/core/Almucantar.kt",
    "core/android/src/main/kotlin/at/stefl/almucantar/core/Lines.kt",
    "core/android/src/main/kotlin/at/stefl/almucantar/core/Types.kt",
]
SWIFT = "core/apple/swift/Sources/Almucantar"
OUTPUT = "web/home/developers/api/index.html"
GITHUB = "https://github.com/andiwand/almucantar/blob/main"

# The names are also the labels and the values of data-lang in the page.
CPP, PY, TS, KT, SW = LANGUAGES = ["C++", "Python", "JavaScript", "Kotlin", "Swift"]

# Each public header, in the order of the page.
SECTIONS = {
    "sun.hpp": "The sun",
    "moon.hpp": "The moon",
    "sky.hpp": "The sky",
    "terrain.hpp": "The terrain",
    "plan.hpp": "The planner",
    "eclipse.hpp": "Eclipses",
    "search.hpp": "Search",
    "view.hpp": "The view",
    "heading.hpp": "The heading",
    "magnetic.hpp": "The magnetic field",
    "types.hpp": "Common types",
    "version.hpp": "The version",
}

ERRORS = {
    CPP: "std::invalid_argument",
    PY: "ValueError",
    TS: "RangeError",
    KT: "IllegalArgumentException",
    SW: "AlmucantarError",
}

# A C++ name whose partner in a binding has another name. The parser checks that it exists.
ALIASES = {
    (TS, "kGalacticCenterLongitudeDeg"): "GALACTIC_CENTER.longitudeDeg",
    (TS, "kGalacticCenterLatitudeDeg"): "GALACTIC_CENTER.latitudeDeg",
    (TS, "kDefaultHeadingDriftDeg2PerS"): "defaults.headingDriftDeg2PerS",
    (TS, "kHeadingFilterSize"): "defaults.headingFilterSize",
}

# The names that only one binding has, with the text for the page.
EXTRAS = {
    PY: {
        "HeadingFilter.variance_deg2": "The variance of the offset: the first value of the covariance.",
    },
    TS: {
        "load": "Loads the WebAssembly module. All functions of this page are methods of the object that it gives. The options go to the Emscripten module, for example `locateFile`.",
        "Almucantar": "The type of the object that `load()` gives.",
        "defaults": "The C++ defaults of all options, as frozen objects.",
    },
    KT: {
        "DirectionLine": "A line of directions in packed form. Make it once with `DirectionLine.of()` or `DirectionLine.fromPath()`, and project it in each frame.",
        "Polylines": "The lines on the screen in packed form. Read the points with `x` and `y`, or convert them with `toList`.",
        "StarCatalog.size": "The number of stars.",
        "HeadingFilter.varianceDeg2": "The variance of the offset: the first value of the covariance.",
        "HeadingFilter.estimate": "The offset and its variance as a `HeadingEstimate`.",
    },
    SW: {
        "StarCatalog.count": "The number of stars.",
        "HeadingFilter.varianceDeg2": "The variance of the offset: the first value of the covariance.",
        "HeadingFilter.estimate": "The offset and its variance as a `HeadingEstimate`.",
        "ElevationHeights": "The heights of an `ElevationGrid`: a collection of `Float` that does not copy the buffer of the core.",
        "AlmucantarError": "The error of all functions, with a `kind` (`invalidArgument` or `other`) and a `message`.",
    },
}

# The unit of a number comes from the end of its C++ name. The longest suffix wins.
UNITS = {
    "_deg2_per_s": "deg²/s",
    "_ut2_per_s": "µT²/s",
    "_arcsec_per_year": "″/year",
    "_deg2": "deg²",
    "_deg": "°",
    "_utc": "Unix s",
    "_hpa": "hPa",
    "_km": "km",
    "_ut": "µT",
    "_c": "°C",
    "_m": "m",
    "_s": "s",
}
PIXELS = {"Camera": "width height fx fy cx cy".split(), "ScreenPoint": ["x", "y"]}
# The numbers without a unit. A new name without a suffix must go here, or its name is wrong.
NO_UNIT = set(
    "w x y z k1 k2 k3 p1 p2 obscuration max_moon_fraction refraction_coefficient rows columns zoom "
    "covariance".split()
)


class ApiError(Exception):
    """The source has something that the generator does not understand."""


def fail(path, text, position, message):
    line = text.count("\n", 0, position) + 1
    raise ApiError(f"{path}:{line}: {message}")


# The model ----------------------------------------------------------------------------------------


@dataclasses.dataclass
class Param:
    name: str
    type: str
    default: str | None = None
    label: str | None = None  # Swift: the argument label, "_" for none
    optional: bool = False  # TypeScript: the name has a "?"


@dataclasses.dataclass
class Function:
    name: str
    params: list[Param]
    result: str
    doc: list[str] = dataclasses.field(default_factory=list)
    throws: bool = False


@dataclasses.dataclass
class Field:
    name: str
    type: str = ""
    default: str | None = None
    doc: list[str] = dataclasses.field(default_factory=list)
    value: int | None = None  # the number of an enumerator, if the source gives it


@dataclasses.dataclass
class Type:
    name: str
    kind: str  # struct, enum, or alias
    fields: list[Field]
    doc: list[str] = dataclasses.field(default_factory=list)
    # The inputs of the constructor that have no default. None: no public constructor.
    required: set[str] | None = None


@dataclasses.dataclass
class Constant:
    name: str
    type: str
    value: str
    doc: list[str] = dataclasses.field(default_factory=list)


@dataclasses.dataclass
class Binding:
    functions: dict[str, list[Function]] = dataclasses.field(default_factory=dict)
    types: dict[str, Type] = dataclasses.field(default_factory=dict)
    constants: set[str] = dataclasses.field(default_factory=set)
    extras: set[str] = dataclasses.field(default_factory=set)


# Text tools ---------------------------------------------------------------------------------------

STRING_OR_COMMENT = re.compile(r'"(?:\\.|[^"\\\n])*"|//[^\n]*|/\*.*?\*/', re.DOTALL)


def blank(text, strings):
    """Replaces the comments (and the content of the strings) with spaces of the same length."""

    def replace(match):
        found = match.group()
        if found.startswith('"'):
            return '"' + " " * (len(found) - 2) + '"' if strings else found
        return re.sub(r"[^\n]", " ", found)

    return STRING_OR_COMMENT.sub(replace, text)


def close(path, mask, start):
    """Returns the position after the bracket that closes the bracket at start."""
    depth = 0
    for i in range(start, len(mask)):
        if mask[i] in "([{":
            depth += 1
        elif mask[i] in ")]}":
            depth -= 1
            if depth == 0:
                return i + 1
    fail(path, mask, start, "a bracket without its end")


def split_top(text, separator=","):
    """Splits at the separators that are not in brackets or strings, without empty parts."""
    mask = re.sub(r"->|=>", "  ", blank(text, True))
    parts, depth, start = [], 0, 0
    for i, c in enumerate(mask):
        if c in "([{<":
            depth += 1
        elif c in ")]}>":
            depth -= 1
        elif c == separator and depth == 0:
            parts.append(text[start:i])
            start = i + 1
    parts.append(text[start:])
    return [" ".join(p.split()) for p in parts if p.strip()]


def norm(name):
    """The same key for the name of a thing in all languages, to find its partner."""
    return re.sub(r"^k(?=[A-Z])", "", name).replace("_", "").lower()


# C++ headers --------------------------------------------------------------------------------------

INCLUDE = re.compile(
    r'#include (<\w+>|"almucantar/(\w+\.hpp)")(\s+// IWYU pragma: export)?'
)
FIELD = re.compile(r"([\w:<>, *]+?) (\w+)(?: = ([^;]+)|\{\})?;")
FUNCTION = re.compile(
    r"(?:\[\[nodiscard\]\] )?([\w:<>, ]+?) (\w+)\((.*)\)(?: noexcept)?;"
)


def parse_header(path):
    """Returns the doc of the header, its includes, and its declarations in order."""
    lines = (ROOT / path).read_text().split("\n")
    header_doc, includes, items = [], [], []
    doc, inside, i = [], "before", 0

    def stop(message):
        raise ApiError(f"{path}:{i + 1}: {message}: {lines[i].strip()}")

    def comment(line):
        """The text of a line with ///, without the space after it."""
        if line.startswith("///<"):
            stop("a ///< comment without a member on its line")
        if not re.match(r"///( |$)", line):
            stop("a doc comment needs a space after ///")
        return line[4:]

    def statement(end):
        """Joins the lines up to the end of the declaration. Returns the code and its ///< text."""
        nonlocal i
        code = []
        while True:
            part, mark, after = lines[i].strip().partition("///<")
            if "//" in part:
                stop("a comment in a declaration")
            code.append(part.strip())
            if part.strip().endswith(end):
                return " ".join(code), [after.strip()] if mark else []
            if mark or i + 1 == len(lines) or not lines[i + 1].strip():
                stop(f"a declaration without its {end!r}")
            i += 1

    def members(end, parse):
        """Parses the members of a struct or an enum up to the line with the end."""
        nonlocal i
        result, text = [], []
        while lines[i + 1].strip() != end:
            i += 1
            line = lines[i].strip()
            if not line:
                if text:
                    stop("a doc comment without a member")
            elif line.startswith("///"):
                text.append(comment(line))
            else:
                code, after = statement(";" if end == "};" and parse is member else ",")
                if text and after:
                    stop("a member with two doc comments")
                result.append(parse(code, text or after))
                text = []
        i += 1
        if text or not result:
            stop("a doc comment without a member, or a type without members")
        return result

    def member(code, text):
        match = FIELD.fullmatch(code)
        if not match:
            stop("not a member that the generator knows")
        return Field(match[2], match[1], match[3], text)

    def enumerator(code, text):
        if not re.fullmatch(r"\w+,", code):
            stop("not an enumerator that the generator knows")
        return Field(code[:-1], doc=text)

    while i < len(lines):
        line = lines[i].strip()
        include = INCLUDE.fullmatch(line)
        if not line:
            if doc and inside == "before" and not header_doc:
                header_doc, doc = doc, []
            elif doc:
                stop("a doc comment without a declaration")
        elif line.startswith("///"):
            doc.append(comment(line))
        elif line == "namespace almucantar {" and inside == "before" and not doc:
            inside = "namespace"
        elif line == "}  // namespace almucantar" and inside == "namespace" and not doc:
            inside = "after"
        elif inside == "before" and not doc and (line == "#pragma once" or include):
            if include and include[2]:
                includes.append(include[2])
        elif inside != "namespace":
            stop("not a line that the generator knows")
        elif match := re.fullmatch(r"struct (\w+) \{", line):
            items.append(Type(match[1], "struct", members("};", member), doc))
            doc = []
        elif match := re.fullmatch(r"enum class (\w+) : std::uint8_t \{", line):
            fields = members("};", enumerator)
            for number, field in enumerate(fields):
                field.value = number
            items.append(Type(match[1], "enum", fields, doc))
            doc = []
        else:
            first = i
            code, after = statement(";")
            if after:
                stop("a ///< comment after a declaration, use /// before it")
            if match := re.fullmatch(r"using (\w+) = ([\w:<>]+);", code):
                items.append(Type(match[1], "alias", [Field("", match[2])], doc))
            elif match := re.fullmatch(
                r"inline constexpr ([\w:]+) (k\w+) = (.+);", code
            ):
                # Two constants without a blank line between them share the comment.
                if (
                    not doc
                    and items
                    and isinstance(items[-1], Constant)
                    and lines[first - 1].strip()
                ):
                    doc = items[-1].doc
                items.append(Constant(match[2], match[1], match[3], doc))
            elif match := FUNCTION.fullmatch(code):
                params = []
                for param in split_top(match[3]):
                    found = re.fullmatch(r"(.+?) (\w+)(?: = (.+))?", param)
                    if not found:
                        stop(f"not a parameter that the generator knows ({param})")
                    params.append(Param(found[2], found[1], found[3]))
                items.append(Function(match[2], params, match[1], doc))
            else:
                stop("not a declaration that the generator knows")
            if not doc:
                stop("a function or a constant without a doc comment")
            doc = []
        i += 1
    if inside == "namespace" or doc:
        raise ApiError(f"{path}: the file ends in the middle of a declaration")
    return header_doc, includes, items


def parse_headers():
    folder = ROOT / HEADERS
    names = {p.name for p in folder.glob("*.hpp")} - {"almucantar.hpp"}
    if names != set(SECTIONS):
        raise ApiError(
            f"SECTIONS and the public headers differ: {names ^ set(SECTIONS)}"
        )
    _, includes, items = parse_header(f"{HEADERS}/almucantar.hpp")
    if set(includes) != names or items:
        raise ApiError(
            "almucantar.hpp must include each public header and declare nothing"
        )
    sections = {name: parse_header(f"{HEADERS}/{name}") for name in SECTIONS}
    seen = {}
    for name, (_, _, items) in sections.items():
        for item in items:
            if item.name in seen:
                raise ApiError(f"{name}: {item.name} is also in {seen[item.name]}")
            seen[item.name] = name
    return sections


# Python -------------------------------------------------------------------------------------------


def parse_python(path, cpp):
    """Parses the pybind11 module. cpp has the C++ functions, for the types of the arguments."""
    source = (ROOT / path).read_text()
    text, mask = blank(source, False), blank(source, True)
    result = Binding()
    attributes = {}

    def arguments(parts, position):
        """The arguments ("name"_a = default), without the doc string at the end."""
        found = []
        for number, part in enumerate(parts):
            match = re.fullmatch(r'"(\w+)"_a(?: = (.+))?', part)
            if match:
                found.append(Param(match[1], "", match[2]))
            elif not (
                number == len(parts) - 1
                and re.fullmatch(r'("(\\.|[^"\\])*"\s*)+', part)
            ):
                fail(
                    path,
                    text,
                    position,
                    f"not an argument that the generator knows: {part}",
                )
        return found

    def python_type(cpp_type, position):
        plain = re.sub(r"^const (.+)&$", r"\1", cpp_type)
        simple = {
            "double": "float", "float": "float", "int": "int", "std::uint32_t": "int", "bool": "bool",
            "std::string_view": "str", "py::bytes": "bytes", "Polyline": "list[ScreenPoint]",
        }  # fmt: skip
        if plain in simple:
            return simple[plain]
        if match := re.fullmatch(r"std::vector<(.+)>", plain):
            return f"list[{python_type(match[1], position)}]"
        if match := re.fullmatch(r"std::array<(\w+), .+>", plain):
            return f"list[{python_type(match[1], position)}]"
        if re.fullmatch(r"[A-Z]\w+", plain):
            return plain
        fail(path, text, position, f"no Python type for {cpp_type}")

    def python_default(value, position):
        if value is None:
            return None
        if match := re.fullmatch(r"(\w+)\{\}", value):
            return f"{match[1]}()"
        if re.fullmatch(r"std::vector<\w+>\{\}", value):
            return "[]"
        if value in attributes:
            return attributes[value]
        if re.fullmatch(r"-?[\d.]+", value):
            return value
        fail(path, text, position, f"no Python value for {value}")

    for match in re.finditer(r"\bm\.(\w+)(\(| =)", mask):
        if match[1] not in ("def", "attr", "doc"):
            fail(path, text, match.start(), f"m.{match[1]} is not known")
    for match in re.finditer(r'\bm\.attr\("(\w+)"\) = (k\w+);', text):
        attributes[match[2]] = match[1]
        result.constants.add(match[1])
    if len(attributes) != len(re.findall(r"\bm\.attr\(", mask)):
        raise ApiError(f"{path}: an m.attr() that the generator does not know")

    for match in re.finditer(r"\bm\.def\(", mask):
        start = match.start()
        parts = split_top(text[match.end() : close(path, mask, match.end() - 1) - 1])
        name = re.fullmatch(r'"(\w+)"', parts[0])
        if not name or name[1] not in cpp:
            fail(path, text, start, f"m.def() without a C++ function: {parts[0]}")
        function = cpp[name[1]]
        types = [p.type for p in function.params]
        if lambda_match := re.match(r"\[\]\s*(?:\((.*?)\))?\s*\{", parts[1]):
            types = []
            for param in split_top(lambda_match[1] or ""):
                types.append(
                    re.sub(r"^const (\w+) \w+$|^(const .+&) \w+$", r"\1\2", param)
                )
        elif parts[1] != f"&{name[1]}":
            fail(path, text, start, f"{name[1]} binds {parts[1]}")
        params = arguments(parts[2:], start)
        if len(params) != len(types):
            fail(
                path,
                text,
                start,
                f"{name[1]} has {len(params)} names for {len(types)} arguments",
            )
        for param, cpp_type in zip(params, types):
            param.type = python_type(cpp_type, start)
            param.default = python_default(param.default, start)
        entry = Function(name[1], params, python_type(function.result, start))
        result.functions.setdefault(name[1], []).append(entry)

    for match in re.finditer(r"\bpy::(class_|enum_)<(\w+)>\s*\(", mask):
        start, kind = match.start(), "struct" if match[1] == "class_" else "enum"
        end = close(path, mask, match.end() - 1)
        head = split_top(text[match.end() : end - 1])
        if head[:2] != ["m", f'"{match[2]}"']:
            fail(
                path, text, start, f"the Python name of {match[2]} is not the C++ name"
            )
        made = Type(match[2], kind, [])
        while not re.match(r"\s*;", mask[end:]):
            method = re.match(r"\s*\.(\w+)\(", mask[end:])
            if not method:
                fail(
                    path, text, end, "not a method of a class that the generator knows"
                )
            first = end + method.end()
            end = close(path, mask, first - 1)
            parts = split_top(text[first : end - 1])
            name = re.fullmatch(r'"(\w+)"', parts[0])
            if method[1] == "def" and parts[0].startswith("py::init"):
                made.required = {
                    p.name for p in arguments(parts[1:], first) if p.default is None
                }
            elif method[1] == "def" and name and name[1] == "__repr__":
                pass
            elif method[1] == "def_property_readonly" and name:
                result.extras.add(f"{match[2]}.{name[1]}")
            elif (
                name
                and method[1]
                in (("value",) if kind == "enum" else ("def_readwrite", "def_readonly"))
                and parts[1].lstrip("&") == f"{match[2]}::{name[1]}"
            ):
                made.fields.append(Field(name[1]))
            else:
                fail(path, text, first, f"{method[1]}({parts[0]}) is not known")
        result.types[match[2]] = made
    return result


# TypeScript ---------------------------------------------------------------------------------------


def parse_typescript(path):
    source = (ROOT / path).read_text()
    text = blank(source, False)
    result = Binding()
    position = 0

    def body(start):
        end = close(path, text, start)
        return split_top(text[start + 1 : end - 1], ";"), end

    def parameter(part):
        match = re.fullmatch(r"(\w+)(\?)?: (.+)", part)
        if not match:
            fail(
                path,
                text,
                position,
                f"not a parameter that the generator knows: {part}",
            )
        # Partial2 is a helper of the file: Partial for the options and for the structs in them.
        kind = match[3].replace("Partial2<", "Partial<")
        return Param(match[1], kind, optional=bool(match[2]))

    while text[position:].strip():
        position += len(text[position:]) - len(text[position:].lstrip())
        rest = text[position:]
        if match := re.match(r"export interface (\w+) \{", rest):
            members, end = body(position + match.end() - 1)
            if match[1] == "Almucantar":
                result.extras.add("Almucantar")
                for part in members:
                    if method := re.fullmatch(r"(\w+)\((.*)\): (.+)", part):
                        params = [parameter(p) for p in split_top(method[2])]
                        entry = Function(method[1], params, method[3])
                        result.functions.setdefault(method[1], []).append(entry)
                    elif value := re.fullmatch(r"readonly (\w+): number", part):
                        result.constants.add(value[1])
                    elif value := re.fullmatch(r"readonly defaults: \{(.+)\}", part):
                        result.extras.add("defaults")
                        for inner in split_top(value[1], ";"):
                            name = re.fullmatch(r"readonly (\w+): .+", inner)
                            if not name:
                                fail(path, text, position, f"not a default: {inner}")
                            result.constants.add(f"defaults.{name[1]}")
                    else:
                        fail(
                            path,
                            text,
                            position,
                            f"not a member that the generator knows: {part}",
                        )
            else:
                made = Type(match[1], "struct", [], required=set())
                for part in members:
                    field = parameter(part)
                    made.fields.append(Field(field.name, field.type))
                    if not field.optional:
                        made.required.add(field.name)
                result.types[match[1]] = made
            position = end
        elif match := re.match(r"export declare const (\w+): number;", rest):
            result.constants.add(match[1])
            position += match.end()
        elif match := re.match(r"export declare const (\w+): (Readonly<)?\{", rest):
            members, end = body(position + match.end() - 1)
            fields = [
                re.fullmatch(r"(?:readonly )?(\w+): (\d+|number)", m) for m in members
            ]
            if not all(fields):
                fail(
                    path,
                    text,
                    position,
                    f"not an enum that the generator knows: {match[1]}",
                )
            if all(f[2] == "number" for f in fields):
                result.constants.update(f"{match[1]}.{f[1]}" for f in fields)
            else:
                values = [Field(f[1], value=int(f[2])) for f in fields]
                result.types[match[1]] = Type(match[1], "enum", values)
            position = end + len(re.match(r"\s*>?;", text[end:]).group())
        elif match := re.match(r"export declare function (\w+)\([^)]*\): [^;]+;", rest):
            result.extras.add(match[1])
            position += match.end()
        elif match := re.match(r"export type (\w+) = ([^;]+);", rest):
            if (
                match[1] not in result.types
            ):  # else it is the type of the values of an enum
                result.types[match[1]] = Type(match[1], "alias", [Field("", match[2])])
            position += match.end()
        elif match := re.match(r"type Partial2<T> = \{[^}]+\};", rest):
            position += match.end()
        else:
            fail(path, text, position, f"not known: {rest.splitlines()[0]}")
    return result


# Kotlin -------------------------------------------------------------------------------------------


def parse_kotlin(paths):
    result = Binding()
    for path in paths:
        source = (ROOT / path).read_text()
        text, mask = blank(source, False), blank(source, True)
        position = 0

        def params(start):
            found = []
            end = close(path, mask, start)
            for part in split_top(text[start + 1 : end - 1]):
                match = re.fullmatch(r"(?:val )?(\w+): (.+?)(?: = (.+))?", part)
                if not match:
                    fail(
                        path,
                        text,
                        start,
                        f"not a parameter that the generator knows: {part}",
                    )
                found.append(Param(match[1], match[2], match[3]))
            return found, end

        while text[position:].strip():
            position += len(text[position:]) - len(text[position:].lstrip())
            rest = mask[position:]
            if match := re.match(
                r"@file:JvmName\([^)]*\)|(package|import) [\w.]+", rest
            ):
                position += match.end()
            elif match := re.match(r"const val (\w+): \w+ = [^\n]+", rest):
                result.constants.add(match[1])
                position += match.end()
            elif match := re.match(r"fun (\w+)\(", rest):
                inputs, end = params(position + match.end() - 1)
                tail = re.match(r": ([\w<>?]+) (=|\{)", mask[end:])
                if not tail:
                    fail(path, text, end, f"{match[1]} has no result type")
                entry = Function(match[1], inputs, tail[1])
                result.functions.setdefault(match[1], []).append(entry)
                end += tail.end()
                if tail[2] == "{":
                    position = close(path, mask, end - 1)
                else:  # the expression goes on to the next line that starts at the first column
                    after = re.search(r"\n(?=[A-Za-z@])", mask[end:])
                    position = end + after.start() if after else len(mask)
            elif match := re.match(r"enum class (\w+) \{", rest):
                end = close(path, mask, position + match.end() - 1)
                values = split_top(text[position + match.end() : end - 1])
                if not all(re.fullmatch(r"[A-Z][A-Z0-9_]*", v) for v in values):
                    fail(
                        path,
                        text,
                        position,
                        f"not an enum that the generator knows: {match[1]}",
                    )
                fields = [Field(v, value=n) for n, v in enumerate(values)]
                result.types[match[1]] = Type(match[1], "enum", fields)
                position = end
            elif match := re.match(r"class (\w+) internal constructor\(", rest):
                # A type of this binding only. EXTRAS has its text.
                result.extras.add(match[1])
                end = close(path, mask, position + match.end() - 1)
                position = close(path, mask, mask.index("{", end))
            elif match := re.match(r"(?:data )?class (\w+)\(", rest):
                inputs, end = params(position + match.end() - 1)
                fields = [Field(p.name, p.type) for p in inputs]
                required = {p.name for p in inputs if p.default is None}
                result.types[match[1]] = Type(
                    match[1], "struct", fields, required=required
                )
                if members := re.match(r"\s*\{", mask[end:]):
                    start = end + members.end()
                    end = close(path, mask, start - 1)
                    for line in re.findall(
                        r"^ {4}(\S.*)$", mask[start:end], re.MULTILINE
                    ):
                        value = re.match(r"(internal )?val (\w+): ", line)
                        if not value:
                            fail(
                                path,
                                text,
                                start,
                                f"not a member that the generator knows: {line}",
                            )
                        if not value[1]:
                            result.extras.add(f"{match[1]}.{value[2]}")
                position = end
            else:
                fail(path, text, position, f"not known: {rest.splitlines()[0]}")
    return result


# Swift --------------------------------------------------------------------------------------------


def parse_swift(folder):
    result = Binding()
    for file in sorted((ROOT / folder).glob("*.swift")):
        path = file.relative_to(ROOT)
        source = file.read_text()
        text, mask = blank(source, False), blank(source, True)

        def params(start, end):
            found = []
            for part in split_top(text[start + 1 : end - 1]):
                match = re.fullmatch(r"(?:(\w+) )?(\w+): (.+?)(?: = (.+))?", part)
                if not match:
                    fail(
                        path,
                        text,
                        start,
                        f"not a parameter that the generator knows: {part}",
                    )
                found.append(Param(match[2], match[3], match[4], match[1]))
            return found

        def declarations(start, end):
            """Gives each declaration between two positions as its first words and its position."""
            position = start
            while mask[position:end].strip():
                position += len(mask[position:end]) - len(mask[position:end].lstrip())
                # A declaration ends at the end of its block, or else at the end of its line.
                i = position
                while True:
                    if i >= end or mask[i] == "\n":
                        # A "{" on the next line belongs to a function.
                        following = re.match(r"\s*(->[^\n]*)?\s*\{", mask[i:end])
                        if not (
                            following
                            and re.match(r"(public|private) func", mask[position:])
                        ):
                            break
                        i += following.end() - 1
                    if mask[i] in "([":
                        i = close(path, mask, i)
                    elif mask[i] == "{":
                        i = close(path, mask, i)
                        break
                    else:
                        i += 1
                yield position, i
                position = i

        def struct(name, start, end):
            made = Type(name, "struct", [])
            for first, last in declarations(start, end):
                code = mask[first:last]
                if match := re.match(
                    r"public var ([\w, ]+): ([^\n{]+?)\s*(\{|$)", code
                ):
                    if match[3]:
                        result.extras.add(f"{name}.{match[1]}")
                    else:
                        made.fields += [Field(f, match[2]) for f in split_top(match[1])]
                elif match := re.match(r"public init\(", code):
                    stop = close(path, mask, first + match.end() - 1)
                    required = {
                        p.name
                        for p in params(first + match.end() - 1, stop)
                        if p.default is None
                    }
                    made.required = (
                        required if made.required is None else made.required & required
                    )
                elif not re.match(
                    r"(@usableFromInline static let c =|var c: sr_|init\(_ c: sr_)",
                    code,
                ):
                    fail(
                        path,
                        text,
                        first,
                        f"not a member that the generator knows: {code[:60]}",
                    )
            return made

        for first, last in declarations(0, len(mask)):
            code = mask[first:last]
            if re.match(r"import \w+$|private func |extension \w+ \{", code):
                continue
            if match := re.match(r"public let (\w+) = ", code):
                result.constants.add(match[1])
            elif match := re.match(r"public func (\w+)\(", code):
                end = close(path, mask, first + match.end() - 1)
                tail = re.match(r"\s*(throws)?\s*-> ([\w\[\]]+)\s*\{", mask[end:])
                if not tail:
                    fail(
                        path,
                        text,
                        first,
                        f"{match[1]} has no result that the generator knows",
                    )
                inputs = params(first + match.end() - 1, end)
                entry = Function(match[1], inputs, tail[2], throws=bool(tail[1]))
                result.functions.setdefault(match[1], []).append(entry)
            elif match := re.match(
                r"public (?:struct|final class) (\w+): [^{]+\{", code
            ):
                if match[1] in EXTRAS[SW]:
                    result.extras.add(match[1])
                else:
                    result.types[match[1]] = struct(
                        match[1], first + match.end(), last - 1
                    )
            elif match := re.match(r"public enum (\w+): Int32[^{]*\{", code):
                fields = []
                for line in mask[first + match.end() : last - 1].split("\n"):
                    case = re.fullmatch(r"\s*case (\w+) = (\d+)\s*", line)
                    if case:
                        fields.append(Field(case[1], value=int(case[2])))
                    elif line.strip():
                        fail(
                            path,
                            text,
                            first,
                            f"not a case that the generator knows: {line}",
                        )
                result.types[match[1]] = Type(match[1], "enum", fields)
            else:
                fail(path, text, first, f"not known: {code.splitlines()[0]}")
    return result


# The partners of the C++ names --------------------------------------------------------------------


class Api:
    def __init__(self):
        self.sections = parse_headers()
        self.items = {
            i.name: i for _, _, items in self.sections.values() for i in items
        }
        functions = {n: i for n, i in self.items.items() if isinstance(i, Function)}
        self.bindings = {
            PY: parse_python(PYTHON, functions),
            TS: parse_typescript(JS),
            KT: parse_kotlin(KOTLIN),
            SW: parse_swift(SWIFT),
        }
        self.missing = []
        self.partners = {name: self.find(item) for name, item in self.items.items()}
        for language, binding in self.bindings.items():
            used = {
                p.name
                for partners in self.partners.values()
                for p in partners.get(language, [])
            }
            names = {
                *binding.functions,
                *binding.types,
                *binding.constants,
                *binding.extras,
            }
            defaults = {n for n in names if n.startswith("defaults.")}
            extras = set(EXTRAS[language])
            if unknown := names - used - extras - defaults:
                raise ApiError(
                    f"{language}: no C++ partner and not in EXTRAS: {sorted(unknown)}"
                )
            if gone := extras - binding.extras:
                raise ApiError(
                    f"{language}: in EXTRAS, but not in the source: {sorted(gone)}"
                )

    def find(self, item):
        """Returns the partners of a C++ item as a list for each language."""
        result = {CPP: [item]}
        for language, binding in self.bindings.items():
            if isinstance(item, Constant):
                names = {norm(n): n for n in binding.constants}
                name = ALIASES.get((language, item.name), names.get(norm(item.name)))
                if name and name not in binding.constants:
                    raise ApiError(
                        f"{language}: ALIASES has {name}, but the source does not"
                    )
                found = [Constant(name, "", "")] if name else []
            else:
                things = (
                    binding.functions if isinstance(item, Function) else binding.types
                )
                names = {norm(n): n for n in things}
                found = things.get(names.get(norm(item.name)), [])
                found = found if isinstance(found, list) else [found]
            if found:
                result[language] = found
                if isinstance(item, Type) and item.kind != "alias":
                    self.compare(language, item, found[0])
            elif not (isinstance(item, Type) and item.kind == "alias"):
                self.missing.append((language, item.name))
        return result

    def compare(self, language, item, partner):
        """Checks the members of a struct or an enum of a binding against C++."""
        ours = {norm(f.name): f for f in item.fields}
        theirs = {norm(f.name): f for f in partner.fields}
        if partner.kind != item.kind:
            raise ApiError(f"{language}: {item.name} is a {partner.kind}")
        if extra := set(theirs) - set(ours):
            raise ApiError(
                f"{language}: {item.name} has members that C++ does not have: {extra}"
            )
        for key, field in ours.items():
            if key not in theirs:
                self.missing.append((language, f"{item.name}::{field.name}"))
            elif theirs[key].value not in (None, field.value):
                raise ApiError(
                    f"{language}: {item.name}::{field.name} has another value than C++"
                )


# The page -----------------------------------------------------------------------------------------

KEYWORDS = {"const", "fun", "func", "throws"}
TOKEN = re.compile(r"(?:std::|py::)?[A-Za-z_]\w*|\d[\d'.]*|\s+|.")


def escape(text):
    return html.escape(text, quote=False)


def span(kind, text):
    return f'<span class="{kind}">{escape(text)}</span>'


def number(value):
    """Writes a C++ number as the page shows it: 30'000 is 30000, and 10.0 is 10."""
    plain = value.replace("'", "")
    return (
        re.sub(r"\.0+$", "", plain) if re.fullmatch(r"-?\d+(\.\d+)?", plain) else plain
    )


def variants(values):
    """One span for each different value, with the languages that have it."""
    groups = {}
    for language, value in values.items():
        groups.setdefault(value, []).append(language)
    if len(groups) == 1 and len(values) == len(LANGUAGES):
        return next(iter(groups))
    return "".join(
        f'<span data-lang="{" ".join(languages)}">{value}</span>'
        for value, languages in groups.items()
    )


class Page:
    def __init__(self, api):
        self.api = api
        self.links = (
            {}
        )  # each name of a type or a function in each language: the anchor
        for name, partners in api.partners.items():
            for found in partners.values():
                self.links.update({p.name: name for p in found})
        self.used_by = {}
        for item in api.items.values():
            types = []
            if isinstance(item, Function):
                types = [p.type for p in item.params] + [item.result]
            elif isinstance(item, Type) and item.kind != "enum":
                types = [f.type for f in item.fields]
            for word in dict.fromkeys(re.findall(r"\w+", " ".join(types))):
                if isinstance(api.items.get(word), Type) and word != item.name:
                    self.used_by.setdefault(word, []).append(item)
        self.inputs = set()  # the structs that a caller can fill
        for item in api.items.values():
            if isinstance(item, Function):
                for param in item.params:
                    self.add_input(param.type)

    def add_input(self, text):
        for word in re.findall(r"\w+", text):
            item = self.api.items.get(word)
            if isinstance(item, Type) and word not in self.inputs:
                self.inputs.add(word)
                for field in item.fields:
                    self.add_input(field.type)

    # Code

    def code(self, text):
        """The colors and the links of a type or of a default value."""
        result = []
        for token in TOKEN.findall(text):
            target = self.links.get(token)
            if token in KEYWORDS:
                result.append(span("k", token))
            elif target and isinstance(self.api.items[target], (Type, Constant)):
                result.append(f'<a class="t" href="#{target}">{escape(token)}</a>')
            elif any(token in names for names in EXTRAS.values()):
                result.append(f'<a class="t" href="#extras">{escape(token)}</a>')
            elif re.match(r"\d|true|false|null|True|False", token):
                result.append(span("n", token))
            elif re.match(r"[A-Za-z_]", token):
                result.append(span("t", token))
            else:
                result.append(escape(token))
        return "".join(result)

    def signature(self, language, function):
        """Returns the declaration as HTML, on one line if it is short."""
        name = span("f", function.name)
        before = {CPP: self.code(function.result) + " ", KT: "fun ", SW: "func "}.get(
            language, ""
        )
        if language in (KT, SW):
            before = span("k", before.strip()) + " "
        after = {
            CPP: "",
            PY: " -> " + self.code(function.result),
            TS: ": " + self.code(function.result),
            KT: ": " + self.code(function.result),
            SW: (" " + span("k", "throws") if function.throws else "")
            + " -> "
            + self.code(function.result),
        }[language]
        params = []
        for param in function.params:
            if language == CPP:
                made = f"{self.code(param.type)} {span('p', param.name)}"
            else:
                label = f"{escape(param.label)} " if param.label else ""
                mark = "?" if param.optional else ""
                made = f"{label}{span('p', param.name)}{mark}: {self.code(param.type)}"
            if param.default is not None:
                made += " = " + self.code(param.default)
            params.append(made)
        line = f"{before}{name}({', '.join(params)}){after}"
        if len(html.unescape(re.sub(r"<[^>]+>", "", line))) <= 76 or not params:
            return line
        inner = "".join(f"\n  {p}," for p in params)
        # C++ has no comma after the last parameter.
        return f"{before}{name}({inner if language != CPP else inner[:-1]}\n){after}"

    # Text

    def text(self, value, where):
        """The doc text as HTML: the code in backticks, and the links to the other entries."""
        parts = value.split("`")
        if len(parts) % 2 == 0:
            raise ApiError(f"{where}: a backtick without its partner")
        result = []
        for number_, part in enumerate(parts):
            if number_ % 2:
                target = re.fullmatch(r"(\w+)(\(\))?", part)
                if target and target[1] in self.links and target[1] != where:
                    anchor = self.links[target[1]]
                    result.append(
                        f'<a href="#{anchor}"><code>{escape(part)}</code></a>'
                    )
                elif target and target[2] and target[1] not in (*self.links, "load"):
                    raise ApiError(
                        f"{where}: the text names {part}, but it is not public"
                    )
                else:
                    result.append(f"<code>{escape(part)}</code>")
                continue

            def link(match):
                name = match[1] or match[2]
                if name not in self.links:
                    raise ApiError(
                        f"{where}: the text names {match[0]}, but it is not public"
                    )
                return f'<a href="#{self.links[name]}"><code>{match[0]}</code></a>'

            result.append(
                re.sub(r"\b(?:([a-z]\w*)\(\)|(k[A-Z]\w+))", link, escape(part))
            )
        return "".join(result)

    def paragraphs(self, doc, where):
        """Splits the doc lines into paragraphs. An indented block is a formula."""
        result, lines, formula = [], [], False
        for line in [*doc, ""]:
            indented = line.startswith("  ")
            if lines and (not line or indented != formula):
                result.append(
                    ("pre", "\n".join(lines)) if formula else ("p", " ".join(lines))
                )
                lines = []
            if line:
                formula = indented
                lines.append(line.strip())
        if any(kind == "pre" and "`" in text for kind, text in result):
            raise ApiError(f"{where}: a formula with a backtick")
        return result

    def doc(self, item):
        """Returns the first sentence, the notes, and the condition of the error."""
        blocks, error = self.paragraphs(item.doc, item.name), None
        if isinstance(item, Function):
            start = "Throws `std::invalid_argument` if "
            before, found, after = blocks[-1][1].partition(start)
            if found:
                if not after.endswith(".") or re.search(r"\. [A-Z]", after):
                    raise ApiError(
                        f"{item.name}: the sentence with the error must be the last one"
                    )
                error = self.text("if " + after, item.name)
                blocks[-1] = ("p", before.strip())
            if any(re.search(r"\b[Tt]hrow", text) for _, text in blocks):
                raise ApiError(
                    f"{item.name}: an error that the generator does not know"
                )
        if not blocks:
            return "", "", error
        if blocks[0][0] != "p":
            raise ApiError(f"{item.name}: the doc starts with a formula")
        first, *rest = re.split(r"(?<=\.) (?=[A-Z`\"])", blocks[0][1], maxsplit=1)
        blocks[0] = ("p", rest[0] if rest else "")
        notes = "".join(
            (
                f"<pre>{escape(text)}</pre>"
                if kind == "pre"
                else f"<p>{self.text(text, item.name)}</p>"
            )
            for kind, text in blocks
            if text
        )
        return self.text(first, item.name), notes, error

    # Entries

    def names(self, name):
        """The name in each language. A language without the thing shows the C++ name."""
        partners = self.api.partners[name]
        return {l: escape(partners.get(l, partners[CPP])[0].name) for l in LANGUAGES}

    def details(self, label, content):
        return f'<details><summary>{label}</summary><div class="inside">{content}</div></details>'

    def function(self, item):
        partners = self.api.partners[item.name]
        first, notes, error = self.doc(item)
        groups = []
        for language in LANGUAGES:
            if language in partners:
                code = "\n\n".join(
                    self.signature(language, f) for f in partners[language]
                )
                groups.append(
                    f'<pre class="sig" data-lang="{language}"><code>{code}</code></pre>'
                )
        content = f"<p>{first}</p>{''.join(groups)}"
        if absent := [l for l in LANGUAGES if l not in partners]:
            content += f'<p class="absent" data-lang="{" ".join(absent)}">Not in this binding.</p>'
        if error:
            name = variants({l: f"<code>{ERRORS[l]}</code>" for l in partners})
            some = f' data-lang="{" ".join(partners)}"' if absent else ""
            content += f'<p class="error"{some}><b>Throws</b> {name} {error}</p>'
        if notes:
            content += self.details("Notes", notes)
        return self.entry(item, content)

    def unit(self, item, field):
        if field.name in PIXELS.get(item.name, []):
            return "px"
        for suffix in sorted(UNITS, key=len, reverse=True):
            if field.name.endswith(suffix):
                return UNITS[suffix]
        is_number = re.search(r"\b(double|float|int)\b", field.type)
        if is_number and field.name not in NO_UNIT:
            raise ApiError(
                f"{item.name}::{field.name}: a number without a unit in its name"
            )
        return ""

    def default(self, item, field):
        """The default of a field in each language, or "required"."""
        value = field.default
        if value is None:
            if re.match(r"std::(vector|array)", field.type):
                value = "empty" if "vector" in field.type else "0"
            elif re.fullmatch(r"[A-Z]\w+", field.type):
                value = "its defaults"
            else:
                raise ApiError(f"{item.name}::{field.name} has no default")
        elif match := re.fullmatch(r"(\w+)::(\w+)", value):
            value = f"<code>{match[2]}</code>"
        elif value in self.api.items:
            constant = self.evaluate(self.api.items[value].value)
            value = f'<a href="#{value}">{constant}</a>'
        else:
            value = f"<code>{escape(self.evaluate(value))}</code>"
        result = {}
        for language in LANGUAGES:
            partner = self.api.partners[item.name].get(language)
            if not partner:
                continue
            required = partner[0].required if language != CPP else None
            if language == TS and item.name in self.partial:
                required = None
            keys = {norm(n) for n in required or ()}
            result[language] = "required" if norm(field.name) in keys else value
        return result

    @property
    def partial(self):
        """The TypeScript structs that a caller can give in part: the options, and those in them."""
        functions = self.api.bindings[TS].functions.values()
        params = [p.type for group in functions for f in group for p in f.params]
        found = set(re.findall(r"Partial<(\w+)>", " ".join(params)))
        for name in list(found):
            found |= {
                f.type for f in self.api.items[name].fields if f.type in self.api.items
            }
        return found - set(params)

    def evaluate(self, value):
        """A number, or the fraction as it is, for example 1/600."""
        plain = re.sub(r"(\d)\.0\b", r"\1", value.replace("'", ""))
        if re.fullmatch(r"-?[\d.]+|true|false", plain):
            return plain.replace("-", "−")
        if match := re.fullmatch(r"(\d+) \* (\d+)", plain):
            return str(ast.literal_eval(match[1]) * ast.literal_eval(match[2]))
        if re.fullmatch(r"\d+ / \d+", plain):
            return plain.replace(" ", "")
        raise ApiError(f"not a value that the generator knows: {value}")

    def type(self, item):
        first, notes, _ = self.doc(item)
        partners = self.api.partners[item.name]
        content = f"<p>{first}</p>" if first else ""
        if users := self.used_by.get(item.name):
            links = ", ".join(
                f'<a href="#{u.name}"><code>{variants(self.names(u.name))}</code></a>'
                for u in users
            )
            content += f'<p class="used">Used by {links}</p>'
        if absent := [l for l in LANGUAGES if l not in partners]:
            text = "Not in this binding."
            if item.kind == "alias":
                text = "This language has no name for it. The signatures show the type."
            content += f'<p class="absent" data-lang="{" ".join(absent)}">{text}</p>'
        if item.kind == "alias":
            present = {
                l: f"<code>{self.code(partners[l][0].fields[0].type)}</code>"
                for l in partners
            }
            return self.entry(item, f"{content}<p>{variants(present)}</p>" + notes)
        fields = {
            language: {norm(f.name): f for f in found[0].fields}
            for language, found in partners.items()
        }
        with_default = item.kind == "struct" and item.name in self.inputs
        rows = []
        for field in item.fields:
            here = {l: fields[l].get(norm(field.name)) for l in partners}
            names = {
                l: f"<code>{f.name if f else 'not in this binding'}</code>"
                for l, f in here.items()
            }
            text = " ".join(self.paragraph(field.doc, f"{item.name}::{field.name}"))
            if item.kind == "enum":
                rows.append(
                    f"<tr><th scope=row>{variants(names)}</th><td>{text}</td></tr>"
                )
                continue
            types = {l: self.field_type(l, field, f) for l, f in here.items() if f}
            cells = f"<th scope=row>{variants(names)}</th><td class=type>{variants(types)}</td>"
            if with_default:
                cells += f"<td class=default>{variants(self.default(item, field))}</td>"
            cells += (
                f"<td class=unit>{self.unit(item, field)}</td><td class=doc>{text}</td>"
            )
            rows.append(f"<tr>{cells}</tr>")
        head = ["Value", "Meaning"]
        if item.kind == "struct":
            head = [
                "Field",
                "Type",
                *(["Default"] if with_default else []),
                "Unit",
                "Meaning",
            ]
        table = (
            f'<table class="{item.kind}"><thead><tr>'
            + "".join(f"<th scope=col>{h}</th>" for h in head)
            + f"</tr></thead><tbody>{''.join(rows)}</tbody></table>"
        )
        count = len(item.fields)
        word = ("value" if item.kind == "enum" else "field") + (
            "s" if count > 1 else ""
        )
        return self.entry(
            item, content + self.details(f"{count} {word}", notes + table)
        )

    def paragraph(self, doc, where):
        """The paragraphs as HTML. The text after a member starts with a small letter in C++."""
        if doc and re.match(r"[a-z]+[ ,]", doc[0]):
            doc = [doc[0][0].upper() + doc[0][1:], *doc[1:]]
        return [self.text(text, where) for _, text in self.paragraphs(doc, where)]

    def field_type(self, language, ours, theirs):
        """The type of a field. pybind11 converts the C++ type, so Python has its own rule."""
        kind = theirs.type
        if language == PY:
            kind = re.sub(r"^std::(?:vector|array)<(\w+).*>$", r"list[\1]", ours.type)
            kind = re.sub(r"\b(double|float)\b", "float", kind)
        return f"<code>{self.code(kind)}</code>"

    def constant(self, item):
        first, notes, _ = self.doc(item)
        partners = self.api.partners[item.name]
        content = f"<p>{first}</p><p>Value: <code>{self.evaluate(item.value)}</code></p>{notes}"
        if absent := [l for l in LANGUAGES if l not in partners]:
            content += f'<p class="absent" data-lang="{" ".join(absent)}">Not in this binding.</p>'
        return self.entry(item, content)

    def entry(self, item, content):
        names = self.names(item.name)
        search = " ".join(
            dict.fromkeys(html.unescape(n).lower() for n in names.values())
        )
        return (
            f'<article class="entry" id="{item.name}" data-names="{search}">'
            f'<h4><a href="#{item.name}">{variants(names)}</a></h4>{content}</article>'
        )

    def section(self, header):
        doc, _, items = self.api.sections[header]
        key = f"{header.removesuffix('.hpp')}-header"
        intro = "".join(f"<p>{t}</p>" for t in self.paragraph(doc, header))
        groups = {
            "Functions": [self.function(i) for i in items if isinstance(i, Function)],
            "Constants": [self.constant(i) for i in items if isinstance(i, Constant)],
            "Types": [self.type(i) for i in items if isinstance(i, Type)],
        }
        body = "".join(
            f'<div class="group"><h3>{label}</h3>{"".join(entries)}</div>'
            for label, entries in groups.items()
            if entries
        )
        return (
            f'<section class="header" id="{key}"><h2>{SECTIONS[header]}</h2>'
            f'<p class="include"><a href="{GITHUB}/{HEADERS}/{header}">'
            f"<code>almucantar/{header}</code></a></p>{intro}{body}</section>"
        )

    def extras(self):
        parts = []
        for language in LANGUAGES[1:]:
            rows = "".join(
                f"<dt><code>{name}</code></dt><dd>{self.text(text, name)}</dd>"
                for name, text in EXTRAS[language].items()
            )
            parts.append(
                f'<div data-lang="{language}"><h3>{language}</h3><dl>{rows}</dl></div>'
            )
        parts.append(
            f'<p data-lang="{CPP}">C++ has nothing more than the entries above.</p>'
        )
        return (
            '<section class="header" id="extras"><h2>Only in one language</h2>'
            f"{''.join(parts)}</section>"
        )

    def contents(self):
        result = []
        for header, title in SECTIONS.items():
            functions = [
                i for i in self.api.sections[header][2] if isinstance(i, Function)
            ]
            links = ""
            for function in functions:
                # A language without the function does not have it in its contents.
                present = self.api.partners[function.name]
                names = {
                    l: n for l, n in self.names(function.name).items() if l in present
                }
                some = len(present) < len(LANGUAGES)
                languages = f' data-lang="{" ".join(names)}"' if some else ""
                links += f'<li{languages}><a href="#{function.name}">{variants(names)}</a></li>'
            key = f"{header.removesuffix('.hpp')}-header"
            inner = f"<ul>{links}</ul>" if links else ""
            result.append(f'<li><a href="#{key}">{title}</a>{inner}</li>')
        result.append('<li><a href="#extras">Only in one language</a></li>')
        return "".join(result)

    def html(self):
        buttons = "".join(
            f'<button type="button" data-set="{l}" aria-pressed="false">{l}</button>'
            for l in LANGUAGES
        )
        sections = "".join(self.section(h) for h in SECTIONS)
        return TEMPLATE.format(
            first=FIRST,
            buttons=buttons,
            contents=self.contents(),
            sections=sections,
            extras=self.extras(),
        )


# The same lines as in web/home/developers/index.html.
FIRST = """<script>
      // Before the first paint: show only the language that the reader chose.
      try {
        document.documentElement.dataset.show = localStorage.getItem("almucantar-language") || "Python";
      } catch {
        document.documentElement.dataset.show = "Python";
      }
    </script>"""

TEMPLATE = """<!doctype html>
<!-- Made by scripts/site/build_api.py from the headers and the bindings. Do not edit it. -->
<html lang="en">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover" />
    <title>API reference – almucantar</title>
    <meta name="description" content="All functions and types of the almucantar core, with the names for C++, Python, JavaScript, Kotlin, and Swift." />
    <meta name="theme-color" content="#070d1c" />
    <link rel="icon" href="../../images/sternstunde.svg" type="image/svg+xml" />
    <link rel="stylesheet" href="/src/style.css" />
    <link rel="stylesheet" href="/src/docs.css" />
    <link rel="stylesheet" href="/src/developers.css" />
    {first}
    <script type="module" src="/src/developers.js"></script>
  </head>
  <body>
    <!-- frame:top -->
    <div class="shell">
      <nav class="side contents" aria-label="Contents"><details class="contents"><summary>Contents</summary><ol>{contents}</ol></details></nav>
      <main class="docs api">
        <!-- frame:hero -->
        <div class="bar" hidden>
          <div class="languages" role="group" aria-label="Language">{buttons}</div>
          <label class="filter"><span>Filter</span><input type="search" placeholder="Filter by name" autocomplete="off" spellcheck="false" /></label>
          <p class="count" role="status"></p>
        </div>
        <div class="entries">{sections}{extras}</div>
      </main>
    </div>
    <!-- frame:footer -->
  </body>
</html>
"""


def prettier(text):
    tool = ROOT / "web/node_modules/.bin/prettier"
    if not tool.exists():
        raise ApiError("prettier is not installed: run npm ci in web/")
    command = [tool, "--stdin-filepath", ROOT / OUTPUT]
    run = subprocess.run(
        command, input=text, capture_output=True, text=True, cwd=ROOT / "web/home"
    )
    if run.returncode:
        raise ApiError(f"prettier failed: {run.stderr}")
    return run.stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument(
        "--check", action="store_true", help="fail if the page is not up to date"
    )
    arguments = parser.parse_args()
    try:
        api = Api()
        page = prettier(Page(api).html())
    except ApiError as error:
        sys.exit(f"build_api.py: {error}")
    for language, name in api.missing:
        print(f"not in the {language} binding: {name}")
    output = ROOT / OUTPUT
    if arguments.check:
        if not output.exists() or output.read_text() != page:
            sys.exit(f"{OUTPUT} is not up to date: run scripts/site/build_api.py")
        print(f"{OUTPUT} is up to date ({len(api.items)} entries)")
        return
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(page)
    print(f"{OUTPUT}: {len(api.items)} entries")


if __name__ == "__main__":
    main()
