const express = require("express");
const mongoose = require("mongoose");
const Todo = require("./models/Todo");

const PORT = process.env.PORT || 3000;
const MONGO_URL = process.env.MONGO_URL || "mongodb://mongo:27017/todos";

const app = express();
app.use(express.json());

// Health check used by Docker and the CI/CD pipeline
app.get("/health", (req, res) => {
  const dbUp = mongoose.connection.readyState === 1;
  res.status(dbUp ? 200 : 503).json({ status: dbUp ? "ok" : "degraded", db: dbUp });
});

// Reject malformed ids before they reach Mongo
app.param("id", (req, res, next, id) => {
  if (!mongoose.isValidObjectId(id)) {
    return res.status(400).json({ error: "Invalid id" });
  }
  next();
});

app.get("/todos", async (req, res) => {
  res.json(await Todo.find().sort({ createdAt: -1 }));
});

app.post("/todos", async (req, res) => {
  const { title, completed } = req.body || {};
  const todo = await Todo.create({ title, completed });
  res.status(201).json(todo);
});

app.get("/todos/:id", async (req, res) => {
  const todo = await Todo.findById(req.params.id);
  if (!todo) return res.status(404).json({ error: "Todo not found" });
  res.json(todo);
});

app.put("/todos/:id", async (req, res) => {
  const { title, completed } = req.body || {};
  const update = {};
  if (title !== undefined) update.title = title;
  if (completed !== undefined) update.completed = completed;

  const todo = await Todo.findByIdAndUpdate(req.params.id, update, {
    new: true,
    runValidators: true,
  });
  if (!todo) return res.status(404).json({ error: "Todo not found" });
  res.json(todo);
});

app.delete("/todos/:id", async (req, res) => {
  const todo = await Todo.findByIdAndDelete(req.params.id);
  if (!todo) return res.status(404).json({ error: "Todo not found" });
  res.json({ message: "Deleted" });
});

app.use((req, res) => res.status(404).json({ error: "Not found" }));

// Express 5 forwards rejected async handlers here
app.use((err, req, res, next) => {
  if (err.name === "ValidationError") {
    return res.status(400).json({ error: err.message });
  }
  if (err.type === "entity.parse.failed") {
    return res.status(400).json({ error: "Invalid JSON body" });
  }
  console.error(err);
  res.status(500).json({ error: "Internal server error" });
});

async function start() {
  try {
    await mongoose.connect(MONGO_URL);
    console.log("Connected to MongoDB");
  } catch (err) {
    console.error("MongoDB connection failed:", err.message);
    process.exit(1);
  }

  const server = app.listen(PORT, () => console.log(`API running on port ${PORT}`));

  // Graceful shutdown so `docker compose down` doesn't cut requests off
  const shutdown = async (signal) => {
    console.log(`${signal} received, shutting down`);
    server.close(async () => {
      await mongoose.connection.close();
      process.exit(0);
    });
  };
  process.on("SIGTERM", shutdown);
  process.on("SIGINT", shutdown);
}

if (require.main === module) start();

module.exports = app;
