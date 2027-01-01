# 0006. Small is a goal, not a cap

**Status:** Accepted (2027-01-01). Replaces [0002](0002-a-budget-of-247-lines.md).

**Decision.** The scripts in `bin/` have no maximum number of lines. Few lines stays a goal, and 247 stays the number the project is known by while it is true. A test checks only that: the size the documents publish is never smaller than the real one, and is the same everywhere. A change that outgrows the number updates it in the same pull request.

**Why.** The cap was met by joining statements, not by removing functions (277 to 247 with no change in behaviour), which makes the code shorter and harder to audit: the opposite of its purpose. It also made a fix wait for room. "Is this needed?" is still asked of every line, in review.

**Cost.** Nothing stops slow growth except review. When the number changes, the tagline changes with it, and GitHub's About, the Railway template and the website are set by hand.
