# Instructions

- Following Playwright test failed.
- Explain why, be concise, respect Playwright best practices.
- Provide a snippet of code with the fix, if possible.

# Test info

- Name: journey.spec.ts >> Test 1: parent adds a child with consent and creates a login code
- Location: tests/e2e/journey.spec.ts:28:1

# Error details

```
Test timeout of 30000ms exceeded.
```

# Page snapshot

```yaml
- generic [active] [ref=e1]:
  - link "Skip to content" [ref=e2] [cursor=pointer]:
    - /url: "#main"
  - main [ref=e3]:
    - link "LearnProof" [ref=e4] [cursor=pointer]:
      - /url: /
    - generic [ref=e5]:
      - heading "Sign in" [level=2] [ref=e6]
      - generic [ref=e7]:
        - generic [ref=e8]:
          - generic [ref=e9]: Email
          - textbox "Email" [required] [ref=e10]
        - generic [ref=e11]:
          - generic [ref=e12]: Password
          - textbox "Password" [required] [ref=e13]
        - alert [ref=e14]: Email or password is not correct, or the email is not confirmed yet.
        - button "Sign in" [ref=e15]
      - paragraph [ref=e16]:
        - text: New here?
        - link "Create an account" [ref=e17] [cursor=pointer]:
          - /url: /signup
  - alert [ref=e18]
```