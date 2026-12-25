import * as esbuild from "esbuild";
import { sassPlugin } from "esbuild-sass-plugin";
import path from "path";
import { fileURLToPath } from "url";
import { Logger } from "sass";
import { select2Plugin } from "./app/javascript/esbuild_plugins/esbuild-select2-plugin.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const isWatch = process.argv.includes("--watch");
// Lors du déploiement, `rake assets:precompile` lance ce build avec un NODE_ENV qui n'est pas forcément "production"
// (ex : "development" sur Scalingo) : on se fie donc aussi à RAILS_ENV.
// Sur la CI (et en RAILS_ENV=test) on n'est jamais en prod : on garde axe-core (application_test) et les sourcemaps.
const isCI = Boolean(process.env.CI) || process.env.RAILS_ENV === "test";
const isProd =
  !isCI &&
  (process.env.NODE_ENV === "production" ||
    process.env.RAILS_ENV === "production");

const config = {
  entryPoints: {
    application: "./app/javascript/application",
    application_agent: "./app/javascript/application_agent",
    application_agent_config: "./app/javascript/application_agent_config",
    charts: "./app/javascript/charts",
    instance_name: "./app/javascript/instance_name",
    lieux_map: "./app/javascript/lieux_map",
    mail: "./app/javascript/mail",
    rdv_plan: "./app/javascript/rdv_plan",
    super_admin: "./app/javascript/super_admin",
  },
  bundle: true,
  target: ["chrome90", "firefox90", "safari15", "edge90"],
  outdir: "app/assets/builds",
  // Les sourcemaps ne servent qu'au debug : on évite de les générer, digérer et embarquer dans le slug en production
  sourcemap: !isProd,
  minify: isProd,
  define: { global: "globalThis" },
  inject: ["./app/javascript/inject-globals.js"],
  plugins: [
    select2Plugin,
    sassPlugin({
      loadPaths: [path.resolve(__dirname, "node_modules")],
      logger: Logger.silent,
    }),
  ],
  loader: { ".svg": "file" },
  resolveExtensions: [".js", ".scss", ".sass", ".css"],
  logLevel: "info",
};

// Uniquement utilisé par les specs d'accessibilité (Rails.env.test?) : inutile en production
if (!isProd) {
  config.entryPoints.application_test = "./app/javascript/application_test";
}

if (isWatch) {
  const ctx = await esbuild.context(config);
  await ctx.watch();
} else {
  await esbuild.build(config);
}
