def clean(value):
    if isinstance(
        value,
        str,
    ):
        return value.strip()

    return ""


def first_value(
    record,
    keys,
):
    for key in keys:
        value = clean(
            record.get(key)
        )

        if value:
            return value

    return ""


def title_of(record):
    return first_value(
        record,
        [
            "title",
            "name",
            "displayName",
            "englishTitle",
        ],
    )


def meaning_of(record):
    return first_value(
        record,
        [
            "meaning",
            "englishMeaning",
            "translation",
            "englishTranslation",
            "explanation",
            "summary",
            "description",
            "significance",
        ],
    )


def original_of(record):
    return first_value(
        record,
        [
            "sanskritText",
            "originalText",
            "mantra",
            "lyrics",
            "text",
            "content",
        ],
    )


def transliteration_of(record):
    return first_value(
        record,
        [
            "romanTransliteration",
            "transliteration",
            "romanizedText",
            "romanText",
        ],
    )


def description_of(record):
    return first_value(
        record,
        [
            "description",
            "summary",
            "explanation",
            "significance",
        ],
    )


def source_of(record):
    return first_value(
        record,
        [
            "source",
            "reference",
            "sourceTitle",
            "citation",
        ],
    )


class ResponseComposer:
    def answer_record(
        self,
        record,
        policy="general",
        content_type=None,
    ):
        title = title_of(
            record
        )

        meaning = meaning_of(
            record
        )

        original = original_of(
            record
        )

        transliteration = (
            transliteration_of(
                record
            )
        )

        description = (
            description_of(
                record
            )
        )

        source = source_of(
            record
        )

        if policy in {
            "meaning",
            "follow_up_meaning",
        }:
            return (
                meaning
                or (
                    "I found this item, but "
                    "a verified meaning is not "
                    "stored for it yet."
                )
            )

        if policy in {
            "original_text",
            "follow_up_original",
        }:
            return (
                original
                or (
                    "I found this item, but "
                    "its verified original text "
                    "is not stored yet."
                )
            )

        if policy in {
            "transliteration",
            "follow_up_transliteration",
        }:
            return (
                transliteration
                or (
                    "I found this item, but "
                    "a verified transliteration "
                    "is not stored yet."
                )
            )

        if policy == "source":
            if source:
                return (
                    "The source for "
                    f"{title or 'this item'} "
                    f"is: {source}"
                )

            return (
                "A separate verified source "
                "field is not stored for this "
                "item yet."
            )

        parts = []

        if title:
            parts.append(
                title
            )

        body = (
            description
            or meaning
            or original
        )

        if (
            body
            and body != title
        ):
            parts.append(
                body
            )

        options = []

        if original:
            options.append(
                "original text"
            )

        if transliteration:
            options.append(
                "transliteration"
            )

        if meaning:
            options.append(
                "meaning"
            )

        if source:
            options.append(
                "source"
            )

        if (
            options
            and content_type
            in {
                "mantra",
                "bhajan",
            }
        ):
            if len(options) == 1:
                tail = options[0]

            else:
                tail = (
                    ", ".join(
                        options[:-1]
                    )
                    + f", or {options[-1]}"
                )

            parts.append(
                "You can also ask me for "
                f"the {tail}."
            )

        if (
            content_type
            == "prayer_set"
        ):
            parts.append(
                "You can ask what this "
                "prayer set includes to see "
                "the steps in the prayer."
            )

        return (
            "\n\n".join(
                part
                for part in parts
                if part
            )
            or (
                "I found the item, but "
                "there is not enough verified "
                "text stored to describe it yet."
            )
        )

    def passage(
        self,
        result,
        max_chars=1400,
    ):
        text = clean(
            result.get("text")
        )

        source = clean(
            result.get("source")
        )

        if not text:
            return (
                "I couldn't find enough "
                "reliable information to "
                "answer that reliably."
            )

        excerpt = text[
            :max_chars
        ]

        if len(text) > max_chars:
            excerpt += "..."

        if source:
            return (
                f"{excerpt}\n\n"
                f"Source: {source}"
            )

        return excerpt