// Source: contoso_comp_db (fabric-sqldatabase)
// Aggregate schema generated from metadata.json (Category A connector).
// NOTE: do NOT re-run `rayfin connector add` for this connector —
// it would replace this file with the placeholder again.

import type { GraphQLBackedConnector } from '@microsoft/rayfin-connector-fabric-graphql';
import type { ConnectorConfig } from '@microsoft/rayfin-connectors';
import type { AppIncidents } from './AppIncidents.js';
import type { CompensationActions } from './CompensationActions.js';
import type { CompensationAuditLog } from './CompensationAuditLog.js';

export type { AppIncidents } from './AppIncidents.js';
export type { CompensationActions } from './CompensationActions.js';
export type { CompensationAuditLog } from './CompensationAuditLog.js';

export const connectorConfig = {
  connector: 'fabric-sqldatabase',
  operations: ['read'],
  entities: {
    AppIncidents: [
      'incidentId',
      'detectedAt',
      'platform',
      'appVersion',
      'metricName',
      'metricValue',
      'status',
      'resolutionNote',
    ],
    CompensationActions: [
      'caseId',
      'incidentId',
      'identityType',
      'identityKey',
      'customerId',
      'victimTier',
      'errorCount',
      'firstErrorAt',
      'estimatedLossJpy',
      'actionStatus',
      'deliveryChannel',
      'couponCode',
      'compensationJpy',
      'operatorEmail',
      'operatorNote',
      'updatedAt',
    ],
    CompensationAuditLog: [
      'auditId',
      'caseId',
      'prevStatus',
      'newStatus',
      'changedBy',
      'changedAt',
      'note',
    ],
  },
} as const satisfies ConnectorConfig;

export type ContosoCompDbSchema = GraphQLBackedConnector<
  {
    AppIncidents: typeof AppIncidents;
    CompensationActions: typeof CompensationActions;
    CompensationAuditLog: typeof CompensationAuditLog;
  },
  typeof connectorConfig
>;
