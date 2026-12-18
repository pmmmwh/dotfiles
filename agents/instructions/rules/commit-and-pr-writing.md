## Commit messages and pull request descriptions

- NEVER add a `Co-Authored-By` trailer for an agent to a commit message.
- NEVER add a "Generated with" footer for an agent to a pull request body.
- End both on the last line of real content: no attribution boilerplate.
- Keep them self-contained. A reviewer should not need the conversation that produced the change, so do not reference the session, the iterations it took, or how the approach was arrived at. Describe the code as it now stands and why.
- NEVER wrap either one, not even a commit message body that is not also a pull request body. Write each paragraph as one continuous line and let GitHub wrap it: hard breaks fight its markdown renderer and make later edits to the description noisy.
