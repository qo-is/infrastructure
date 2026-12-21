# Prometheus

This module enables the main Prometheus server which scrapes and stores time series data.

## Web UI

Prometheus: https://prometheus.qo.is, Alertmanager: https://prometheus.qo.is/alertmanager/ (kanidm `sysadmin` login).

The login goes through [kanidm-oauth2-proxy](../kanidm-oauth2-proxy/README.md) instance `prometheus`.

## Storage

Data is stored the default prometheus location with the default retention. **Data is not backed up.**

## References

Prometheus has [an excellent documentation page](https://prometheus.io/docs/concepts/data_model/) that describes the fundamental concept and configuration options.
