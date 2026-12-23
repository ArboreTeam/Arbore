# ADR 0008 — Mistral AI as the single AI provider

- **Status**: Accepted
- **Date**: 2026-11-29 (PR #871)
- **Deciders**: Arbore team

## Context

Two backend routes call a language model: the assistant (`POST /chat`) and the plant health diagnosis (`POST /diagnose`). They carry photos that users take in their homes. The backend goes through the `LLMProvider` abstraction (`ArboreBackend/llmprovider.go`).

Mistral has been in service since 2026-09-20 (#555, #556). Gemini, however, was still implemented and selectable through the `AI_PROVIDER` variable. The published privacy policy (version 2.5) states that the assistant and the diagnosis go through Mistral AI, hosted in the European Union, with no transfer outside the EU. A single environment value was enough to contradict that text.

Decision drivers:

- keep the privacy policy's promise by construction, not by the care of whoever deploys;
- data regime: Gemini's free tier provides for human review and asks not to submit personal information to it;
- hosting in the EU.

## Decision

**Mistral AI is the only AI provider.** Gemini is removed from the code (its implementation, its tests and its `GEMINI_*` variables). `AI_PROVIDER` defaults to `mistral`, and any other value, `gemini` included, **makes startup fail** with a message giving the reason. A test locks this behaviour.

In the Mistral console, two settings stay disabled: data usage for improving the services, and Labs models, whose activation cancels the first setting.

## Consequences

### Positive

- The privacy policy can no longer be contradicted by an environment variable: there is no second recipient left.
- A single implementation to test (`ArboreBackend/mistral_provider_test.go`).
- The `LLMProvider` abstraction remains: adding a provider does not touch the handlers.

### Negative

- No automatic fallback: an outage or an exhausted quota at Mistral cuts the assistant and the diagnosis. The provider is fixed at startup.
- Restoring another provider requires republishing the policy and informing users.
- A single key shared by all users; it is protected by per-user quotas and by global throttling (`ArboreBackend/llm_throttle.go`).

### Neutral

- Both routes share the same model (`ministral-8b-2512` as of 2026-11-29).

## Alternatives considered

- **Keep Gemini as a fallback** — rejected: a selectable fallback is an open door to processing outside the announced scope, and its free tier provides for human review of content.
- **Silent fallback to Mistral when `AI_PROVIDER` holds another value** — rejected: it would give false certainty to whoever sets the value and hide a configuration to fix.

## Links

- [LLM providers — status, quotas and switching](../operations/llm-providers.md)
- [PR #871 — remove Gemini](https://github.com/ArboreTeam/Arbore/pull/871)
- [PR #556 — implement the Mistral provider](https://github.com/ArboreTeam/Arbore/pull/556)
- [`ArboreBackend/mistral_provider.go`](../../../ArboreBackend/mistral_provider.go)
