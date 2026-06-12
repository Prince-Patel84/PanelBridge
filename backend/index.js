const express = require("express");
const multer = require("multer");
const http = require("http");
const WebSocket = require("ws");
const cors = require("cors");
const fs = require("fs"); // + Read offline image
const path = require("path");

const app = express();
app.use(cors());

const server = http.createServer(app);
const wss = new WebSocket.Server({ server });

const upload = multer({ storage: multer.memoryStorage() });
const PASSWORD_FILE = path.join(__dirname, "password.txt");
const ADMIN_PASSWORD_FILE = path.join(__dirname, "admin_password.txt");

let clients = [];
let latestImage = null;
let lastCaptureTime = 0;
const IMAGE_CACHE_TTL = 5000;

let shouldCapture = false;
let captureInterval = null;
let currentVideoStatus = "offline"; // 'offline' or 'online'
let offlineImage;
try {
  offlineImage = fs.readFileSync(path.join(__dirname, "camera_offline.png"));
} catch (err) {
  console.warn("⚠️ camera_offline.png not found, using fallback.");
  offlineImage = Buffer.alloc(0); // blank buffer
}

// === Start periodic capture if any clients exist ===
function startAutoCapture() {
  if (captureInterval) return;

  console.log("📡 Starting auto-capture loop");
  captureInterval = setInterval(() => {
    if (clients.length > 0) {
      const now = Date.now();
      const imageIsFresh = latestImage && (now - lastCaptureTime <= IMAGE_CACHE_TTL);
      if (!imageIsFresh) {
        shouldCapture = true;
      }
    }
  }, 5000);
}

// === Stop capture loop if no clients remain ===
function stopAutoCaptureIfNeeded() {
  if (clients.length === 0 && captureInterval) {
    clearInterval(captureInterval);
    captureInterval = null;
    console.log("🛑 Stopped auto-capture (no clients)");
  }
}

// === Notify all clients with current live data ===
function broadcastStatusUpdate() {
  const payload = JSON.stringify({
    type: "status",
    count: clients.length,
    camera: currentVideoStatus,
  });

  clients.forEach(ws => {
    if (ws.readyState === WebSocket.OPEN) {
      ws.send(payload);
    }
  });
}

// + Send offline image if video is offline
function sendOfflineImageToClients() {
  clients.forEach(ws => {
    if (ws.readyState === WebSocket.OPEN) {
      ws.send(offlineImage); // Send red cross image
    }
  });
}

app.get("/", (_, res) => {
  res.send("Server is running");
});


function getStoredPassword() {
  return fs.existsSync(PASSWORD_FILE)
    ? fs.readFileSync(PASSWORD_FILE, "utf8").trim()
    : null;
}

function setStoredPassword(newPassword) {
  fs.writeFileSync(PASSWORD_FILE, newPassword.trim(), "utf8");
}

function getAdminPassword() {
  return fs.existsSync(ADMIN_PASSWORD_FILE)
    ? fs.readFileSync(ADMIN_PASSWORD_FILE, "utf8").trim()
    : null;
}


// Auth endpoint
app.post("/auth", express.json(), (req, res) => {
  const { password } = req.body;
  const storedPassword = getStoredPassword();

  if (password === storedPassword) {
    res.status(200).send({ success: true });
  } else {
    res.status(401).send({ success: false, message: "Invalid password" });
  }
});

app.post("/set-password", express.json(), (req, res) => {
  const { adminPassword, newPassword } = req.body;

  if (!adminPassword || !newPassword) {
    return res.status(400).send({ success: false, message: "Missing fields" });
  }

  const correctAdmin = getAdminPassword();

  if (adminPassword !== correctAdmin) {
    return res.status(403).send({ success: false, message: "Admin password incorrect" });
  }

  setStoredPassword(newPassword);
  res.status(200).send({ success: true, message: "User password updated" });
});



// ========== Laptop Poll ==========
app.get("/shouldCaptureOnce", (req, res) => {
  const captureNow = shouldCapture;
  shouldCapture = false;
  res.send({ capture: captureNow });
});

// ========== Laptop Upload ==========
app.post("/uploadImage", upload.single("image"), (req, res) => {
  if (!req.file) return res.status(400).send({ error: "No image" });

  if(currentVideoStatus === "offline") {
    currentVideoStatus = "online";
    broadcastStatusUpdate(); // notify clients of camera status
  }
  latestImage = req.file.buffer;
  lastCaptureTime = Date.now();

  console.log(`📷 Image received, broadcasting to ${clients.length} client(s)`);

  // Broadcast image to all WebSocket clients
  clients.forEach(ws => {
    if (ws.readyState === WebSocket.OPEN) {
      ws.send(latestImage);
    }
  });

  res.send({ status: "broadcasted" });
});

// ========== Update Video Status ==========
app.post("/videoStatus", express.json(), (req, res) => {
  const { status } = req.body;
  if (status !== currentVideoStatus) {
    currentVideoStatus = status;
    console.log("📡 Video status updated:", status);
    broadcastStatusUpdate(); // notify clients of camera status

    if (status === "offline") {
      sendOfflineImageToClients(); // + Send red cross image to clients
    }
  }
  res.sendStatus(200);
});

// ========== Get Video Status ==========
app.get("/getVideoStatus", (req, res) => {
  res.json({ status: currentVideoStatus });
});

// ========== Get Live Viewer Count ==========
app.get("/getLiveViewers", (req, res) => {
  res.json({ liveViewers: clients.length });
});

// ========== WebSocket ==========
wss.on("connection", ws => {
  clients.push(ws);
  console.log("🟢 WebSocket connected, total:", clients.length);

  // Send current image or offline image
  if (currentVideoStatus === "online" && latestImage) {
    ws.send(latestImage);
  } else {
    ws.send(offlineImage); // + Show offline image on connect
  }

  // Start loop if first client
  startAutoCapture();

  // Send initial status
  broadcastStatusUpdate();

  ws.on("close", () => {
    clients = clients.filter(c => c !== ws);
    console.log("🔴 WebSocket disconnected, remaining:", clients.length);
    stopAutoCaptureIfNeeded();
    broadcastStatusUpdate(); // update live count
  });
});

// ========== Start Server ==========
const PORT = 8000;
server.listen(PORT, "0.0.0.0", () => {
  console.log(`✅ Server running on port ${PORT}`);
});
