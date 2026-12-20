NEUTRALS = {"black", "white", "grey", "gray", "navy", "beige", "camel", "olive", "brown", "cream", "tan", "khaki", "charcoal", "ivory"}

FAMILIES = {
    "blue": {"blue", "light blue", "sky blue", "denim", "teal"},
    "red": {"red", "burgundy", "maroon", "pink", "rust", "orange"},
    "green": {"green", "mint", "sage", "lime"},
    "yellow": {"yellow", "mustard", "gold"},
    "purple": {"purple", "lavender", "violet"},
}


def norm(color: str) -> str:
    return color.strip().lower()


def is_neutral(color: str) -> bool:
    return norm(color) in NEUTRALS or norm(color) == ""


def family(color: str) -> str:
    c = norm(color)
    for name, members in FAMILIES.items():
        if c in members:
            return name
    return c
