import json
import re
from pathlib import Path


ROOT = Path(__file__).parent

RAW_DIR = (
    ROOT
    / "data"
    / "raw"
)


def load_by_id(filename):
    path = (
        RAW_DIR
        / filename
    )

    if not path.exists():
        return {}

    with path.open(
        "r",
        encoding="utf-8",
    ) as f:
        rows = json.load(f)

    return {
        str(row.get("id")): row
        for row in rows
        if (
            isinstance(row, dict)
            and row.get("id")
        )
    }


def get_title(record):
    for key in [
        "title",
        "name",
        "displayName",
        "englishTitle",
    ]:
        value = record.get(
            key
        )

        if (
            isinstance(value, str)
            and value.strip()
        ):
            return value.strip()

    return ""


class PrayerResolver:
    def __init__(self):
        self.mantras = (
            load_by_id(
                "mantras.json"
            )
        )

        self.mantra_groups = (
            load_by_id(
                "mantra_groups.json"
            )
        )

    def wants_contents(
        self,
        text,
    ):
        text = (
            text.lower()
            .strip()
        )

        patterns = [
            r"\binclude\b",
            r"\bincludes\b",
            r"\bcontains\b",
            r"\bcontain\b",
            r"\bwhat is in\b",
            r"\bwhat's in\b",
            r"\bsteps\b",
            r"\bsequence\b",
            r"\bconsist\b",
            r"\bconsists\b",
            r"\bmade of\b",
        ]

        return any(
            re.search(
                pattern,
                text,
            )
            for pattern in patterns
        )

    def format_contents(
        self,
        prayer_set,
    ):
        items = prayer_set.get(
            "items",
            [],
        )

        title = (
            get_title(
                prayer_set
            )
            or "Prayer Set"
        )

        if not items:
            return (
                f"{title} does not "
                "currently have any "
                "stored items."
            )

        lines = [
            f"{title} includes:"
        ]

        step = 1

        for item in items:
            if not isinstance(
                item,
                dict,
            ):
                continue

            item_type = str(
                item.get(
                    "type",
                    "",
                )
            ).strip()

            if (
                item_type
                == "instruction"
            ):
                instruction = str(
                    item.get(
                        "instruction",
                        "",
                    )
                ).strip()

                if instruction:
                    lines.append(
                        f"{step}. "
                        "Instruction: "
                        f"{instruction}"
                    )

                    step += 1

            elif (
                item_type
                == "mantraGroup"
            ):
                group_id = str(
                    item.get(
                        "id",
                        "",
                    )
                ).strip()

                group = (
                    self.mantra_groups
                    .get(group_id)
                )

                if not group:
                    lines.append(
                        f"{step}. "
                        "Mantra group: "
                        f"{group_id}"
                    )

                    step += 1
                    continue

                group_title = (
                    get_title(
                        group
                    )
                    or "Mantra Group"
                )

                lines.append(
                    f"{step}. "
                    f"{group_title}"
                )

                mantra_ids = (
                    group.get(
                        "mantraIds",
                        [],
                    )
                )

                for mantra_id in (
                    mantra_ids
                ):
                    mantra_id = str(
                        mantra_id
                    )

                    mantra = (
                        self.mantras
                        .get(
                            mantra_id
                        )
                    )

                    if mantra:
                        mantra_title = (
                            get_title(
                                mantra
                            )
                            or mantra_id
                        )
                    else:
                        mantra_title = (
                            mantra_id
                        )

                    lines.append(
                        "   - "
                        f"{mantra_title}"
                    )

                step += 1

        if len(lines) == 1:
            return (
                f"{title} has stored "
                "items, but VedaBot could "
                "not expand them yet."
            )

        return "\n".join(
            lines
        )