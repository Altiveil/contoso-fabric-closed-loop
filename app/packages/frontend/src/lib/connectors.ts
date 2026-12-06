// Connector wiring maps for this app.
// The CLI could not maintain this file automatically (template layout),
// so it is kept by hand: one entry per connector in rayfin/rayfin.yml,
// keyed by the exact YAML name.

import {
  connectorConfig as contosoCompDbConfig,
  type ContosoCompDbSchema,
} from '../../../../rayfin/connectors/contoso_comp_db/schema';

export type AppConnectorsSchema = {
  contoso_comp_db: ContosoCompDbSchema;
};

export const connectorConfigs = {
  contoso_comp_db: contosoCompDbConfig,
};
