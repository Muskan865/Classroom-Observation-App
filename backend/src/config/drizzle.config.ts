import "dotenv/config";
import { defineConfig } from "drizzle-kit";
import * as process from "process";

export default defineConfig({
  schema: "./src/db/schema/index.ts",
  out: "./src/db/migrations",
  dialect: "postgresql",
  dbCredentials: {
    url: process.env.DATABASE_URL!,
  },
});


  

