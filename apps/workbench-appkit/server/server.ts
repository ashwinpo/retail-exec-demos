import { analytics, createApp, genie, lakebase, server } from '@databricks/appkit';
import { registerWorkbenchRoutes } from './workbench-routes';
import { ensureDecisionTables } from './decisions';
import { protectServer } from './security';

createApp({
  // Query results cache in Lakebase when healthy, in memory otherwise. Non-strict: the app must start even if the
  // persistent cache schema cannot be created (the app SP is not given rights on the appkit schema).
  cache: { enabled: true, strictPersistence: false },
  plugins: [analytics(), genie(), lakebase(), server()],
  async onPluginsReady(appkit) {
    appkit.server.extend((app) => {
      app.disable('x-powered-by');
    });
    await ensureDecisionTables(appkit);
    registerWorkbenchRoutes(appkit);
  },
})
  .then((appkit) => protectServer(appkit.server.getServer()))
  .catch(console.error);
