---
bump: patch
---

# README examples use a version that exists

The examples for the `ci` and `release` actions named `@v0.1.0`, a tag that doesn't exist, so a copied workflow failed. They now use `@0`, the latest 0.x, like the other examples. The README also calls the button in chagg by its name, **Approve release**.
