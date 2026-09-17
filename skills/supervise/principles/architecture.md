# Architecture principles

- **List the hard requirements, then check the design against each one by name.** "Requirement X: holds / breaks because ...". One broken requirement sinks the design regardless of its other merits.
- **Fit the architecture to the problem, not the problem to the architecture.** If the requirements have to be reinterpreted to make the design fit, the design is wrong.
- **Can it hold the load it will actually face**: data volume, latency, change over time, online vs. offline?
- **Prefer the simplest structure that meets every requirement.**
