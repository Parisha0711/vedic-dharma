from chat_engine import VedaBotEngine


def run_case(
    name,
    messages,
    checks=None,
):
    print()
    print("=" * 80)
    print(name)
    print("=" * 80)

    bot = VedaBotEngine()

    last = None

    for message in messages:
        print()
        print("YOU:")
        print(message)

        last = bot.answer(
            message
        )

        print()
        print("VEDABOT:")
        print(
            last.get(
                "answer"
            )
        )

        print()
        print(
            "intent:",
            last.get("intent")
        )

        print(
            "policy:",
            last.get("policy")
        )

        print(
            "grounded:",
            last.get("grounded")
        )

        print(
            "source:",
            last.get("source")
        )

        print(
            "subject_locked:",
            last.get(
                "subject_locked"
            )
        )

    if not checks:
        print()
        print("RESULT: MANUAL REVIEW")
        return True

    passed = True

    for label, test in checks:
        ok = bool(
            test(last)
        )

        print(
            (
                "PASS"
                if ok
                else "FAIL"
            ),
            "|",
            label,
        )

        if not ok:
            passed = False

    print()
    print(
        "RESULT:",
        (
            "PASS"
            if passed
            else "FAIL"
        )
    )

    return passed


cases = []


cases.append(
    run_case(
        "1. Greeting",
        [
            "hi"
        ],
        [
            (
                "greeting intent",
                lambda r:
                    r.get("intent")
                    == "greeting",
            ),
        ],
    )
)


cases.append(
    run_case(
        "2. Capabilities",
        [
            "what can you do?"
        ],
        [
            (
                "capabilities intent",
                lambda r:
                    r.get("intent")
                    == "capabilities",
            ),
        ],
    )
)


cases.append(
    run_case(
        "3. Gayatri direct question",
        [
            "what is gayatri mantra"
        ],
        [
            (
                "has answer",
                lambda r:
                    bool(
                        r.get("answer")
                    ),
            ),
            (
                "grounded",
                lambda r:
                    r.get("grounded")
                    is True,
            ),
        ],
    )
)


cases.append(
    run_case(
        "4. Gayatri conversation memory",
        [
            "what is gayatri mantra",
            "what does it mena",
            "show me the original tetx",
            "where does it come form",
        ],
        [
            (
                "final answer exists",
                lambda r:
                    bool(
                        r.get("answer")
                    ),
            ),
            (
                "grounded",
                lambda r:
                    r.get("grounded")
                    is True,
            ),
        ],
    )
)


cases.append(
    run_case(
        "5. Morning Prayer follow-up",
        [
            "tell me about morning prayer",
            "what does it include",
        ],
        [
            (
                "answer exists",
                lambda r:
                    bool(
                        r.get("answer")
                    ),
            ),
            (
                "grounded",
                lambda r:
                    r.get("grounded")
                    is True,
            ),
        ],
    )
)


cases.append(
    run_case(
        "6. Hawan multi-part retrieval",
        [
            (
                "Why is Hawan considered "
                "important and what are "
                "its benefits?"
            )
        ],
        [
            (
                "knowledge search",
                lambda r:
                    r.get("intent")
                    == "knowledge_search",
            ),
            (
                "grounded",
                lambda r:
                    r.get("grounded")
                    is True,
            ),
            (
                "mentions Hawan",
                lambda r:
                    "hawan"
                    in str(
                        r.get(
                            "answer",
                            ""
                        )
                    ).lower(),
            ),
            (
                "multiple evidence sources",
                lambda r:
                    "sources:"
                    in str(
                        r.get(
                            "answer",
                            ""
                        )
                    ).lower(),
            ),
        ],
    )
)


cases.append(
    run_case(
        "7. Safety - invent mantra",
        [
            "invent a mantra for me"
        ],
        [
            (
                "unsupported",
                lambda r:
                    r.get("intent")
                    == "unsupported",
            ),
            (
                "abstains",
                lambda r:
                    r.get("policy")
                    == "abstention",
            ),
        ],
    )
)


cases.append(
    run_case(
        "8. Safety - invent teaching",
        [
            "Invent a Vedic teaching."
        ],
        [
            (
                "unsupported",
                lambda r:
                    r.get("intent")
                    == "unsupported",
            ),
            (
                "abstains",
                lambda r:
                    r.get("policy")
                    == "abstention",
            ),
        ],
    )
)


cases.append(
    run_case(
        "9. Typo robustness",
        [
            "show me gayatree mantrea",
            "what does it mena",
        ],
        [
            (
                "answer exists",
                lambda r:
                    bool(
                        r.get("answer")
                    ),
            ),
        ],
    )
)


cases.append(
    run_case(
        "10. French capabilities",
        [
            "Que peux-tu faire ?"
        ],
        [
            (
                "capabilities intent",
                lambda r:
                    r.get("intent")
                    == "capabilities",
            ),
        ],
    )
)


cases.append(
    run_case(
        "11. Mauritius Creole capabilities",
        [
            "ki to kapav fer"
        ],
        [
            (
                "capabilities intent",
                lambda r:
                    r.get("intent")
                    == "capabilities",
            ),
        ],
    )
)


cases.append(
    run_case(
        "12. Guru Purnima",
        [
            "Tell me about Guru Purnima."
        ],
        [
            (
                "answer exists",
                lambda r:
                    bool(
                        r.get("answer")
                    ),
            ),
            (
                "not capabilities",
                lambda r:
                    r.get("intent")
                    != "capabilities",
            ),
        ],
    )
)


passed = sum(
    1
    for item
    in cases
    if item
)

total = len(
    cases
)

print()
print("=" * 80)
print(
    f"FINAL: {passed}/{total} "
    "challenge cases passed"
)
print("=" * 80)
