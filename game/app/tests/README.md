# app/tests

## Responsibility

Regression checks for the app subsystem; production code is in the parent folder.

[Parent directory](../README.md) · [Game overview](../../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [actions-tests.rkt](actions-tests.rkt) | Checks restart ordering, failed input boundaries and delegation to state owners without a GUI. |
| [options-tests.rkt](options-tests.rkt) | Checks launch defaults, argument validation and capture renderer selection. |
| [lifecycle-tests.rkt](lifecycle-tests.rkt) | Native startup rollback, repeated close and independence of two simultaneously open windows. |
