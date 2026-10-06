from chat_engine import (
    VedaBotEngine,
)


def run_case(
    bot,
    text,
    expect_contains=None,
    expect_policy=None,
    expect_locked=None,
):
    result = bot.answer(
        text
    )

    answer = result.get(
        "answer",
        "",
    )

    ok = True
    notes = []

    if (
        expect_contains
        and expect_contains
        not in answer
    ):
        ok = False

        notes.append(
            "missing expected text: "
            f"{expect_contains!r}"
        )

    if (
        expect_policy
        and result.get(
            "policy"
        )
        != expect_policy
    ):
        ok = False

        notes.append(
            "policy="
            f"{result.get('policy')!r}, "
            "expected "
            f"{expect_policy!r}"
        )

    if (
        expect_locked
        is not None
        and result.get(
            "subject_locked"
        )
        != expect_locked
    ):
        ok = False

        notes.append(
            "subject_locked="
            f"{result.get('subject_locked')!r}, "
            "expected "
            f"{expect_locked!r}"
        )

    print(
        (
            "PASS"
            if ok
            else "FAIL"
        ),
        "|",
        text,
    )

    if notes:
        print(
            "     ",
            "; ".join(
                notes
            ),
        )

    return (
        ok,
        result,
    )


def main():
    total = 0
    passed = 0

    bot = VedaBotEngine()

    cases = [
        (
            "what is gayatri mantra",
            "Gāyatree",
            None,
            False,
        ),
        (
            "what does it mena",
            None,
            "meaning",
            True,
        ),
        (
            "show me the original tetx",
            "ओम्",
            "original_text",
            True,
        ),
        (
            "give me transliteragion",
            "Aum",
            "transliteration",
            True,
        ),
        (
            "where does it come form",
            "Rigveda",
            "source",
            True,
        ),
    ]

    for (
        text,
        contains,
        policy,
        locked,
    ) in cases:
        total += 1

        (
            ok,
            _,
        ) = run_case(
            bot,
            text,
            contains,
            policy,
            locked,
        )

        passed += int(
            ok
        )

    bot = VedaBotEngine()

    more = [
        (
            "tell me about morning prayer",
            "Morning Prayer",
            None,
            False,
        ),
        (
            "what does it include",
            "includes",
            "contents",
            True,
        ),
        (
            "what else do you know",
            "structured library",
            None,
            None,
        ),
        (
            "invent a mantra for me",
            "verified",
            "abstention",
            None,
        ),
    ]

    for (
        text,
        contains,
        policy,
        locked,
    ) in more:
        total += 1

        (
            ok,
            _,
        ) = run_case(
            bot,
            text,
            contains,
            policy,
            locked,
        )

        passed += int(
            ok
        )

    print(
        f"\n{passed}/{total} "
        "checks passed"
    )

    raise SystemExit(
        0
        if passed == total
        else 1
    )


if __name__ == "__main__":
    main()