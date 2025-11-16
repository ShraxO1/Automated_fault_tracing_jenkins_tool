# Automated Fault Tracing (Jenkins-style)

FastAPI service that ingests CI logs, classifies failure types using a YAML taxonomy,
optionally applies a TF–IDF + Logistic Regression model, summarizes the error,
and ranks likely culprit commits.

This folder layout mirrors your `Automated_fault_tracing_jenkins_tool` repo so you
can drop it in or compare it directly.
