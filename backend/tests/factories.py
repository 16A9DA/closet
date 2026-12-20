from app.models import Category, ClothingItem, Fit

_n = 0


def item(name, category, color="black", fit=Fit.regular, formality=3, warmth=2, subtype="", times_worn=0, **kw):
    global _n
    _n += 1
    return ClothingItem(id=f"i{_n:05d}", name=name, category=category, primary_color=color, fit=fit,
                        formality=formality, warmth=warmth, subtype=subtype, times_worn=times_worn, **kw)


def wardrobe():
    C = Category
    return [
        item("White Oxford shirt", C.top, "white", Fit.relaxed, 3, 2),
        item("Light blue shirt", C.top, "light blue", Fit.regular, 3, 2),
        item("Black tee", C.top, "black", Fit.regular, 2, 1),
        item("Navy quarter-zip", C.layer, "navy", Fit.regular, 3, 3, "quarter-zip"),
        item("Grey quarter-zip", C.layer, "grey", Fit.regular, 3, 3, "quarter-zip"),
        item("Cream quarter-zip", C.layer, "cream", Fit.regular, 3, 3, "quarter-zip"),
        item("Black puffer", C.outerwear, "black", Fit.baggy, 2, 5, "puffer"),
        item("Olive puffer", C.outerwear, "olive", Fit.baggy, 2, 5, "puffer"),
        item("Brown leather jacket", C.outerwear, "brown", Fit.regular, 3, 3, "leather jacket"),
        item("Camel long coat", C.outerwear, "camel", Fit.regular, 4, 4, "long coat"),
        item("Black baggy jeans", C.bottom, "black", Fit.baggy, 2, 2, "jeans"),
        item("Beige chinos", C.bottom, "beige", Fit.regular, 3, 2, "chinos"),
        item("Grey pleated balloon pants", C.bottom, "grey", Fit.baggy, 4, 2, "pleated balloon trousers"),
        item("White sneakers", C.shoes, "white", Fit.regular, 2, 1, "sneakers"),
        item("Black derby shoes", C.shoes, "black", Fit.regular, 4, 1, "derby"),
    ]
