import java.util.Collections;

// Reads workouts.csv (columns: Type, Length, Date), sorts by date,
// and draws one barbell per workout in a grid, read left to right, top to bottom.
// Plate colour: Chest = red, Arms = blue, Legs = green
// Plate size scales with workout length (minutes).
// Hover over a barbell to see its exact length and watch it lift.

ArrayList<Workout> workouts = new ArrayList<Workout>();
int skipped = 0;
boolean loadError = false;   // true if workouts.csv couldn't be found

float minTime = Float.MAX_VALUE;
float maxTime = 0;
float minSize, maxSize;

// Colour theme (dark navy background, light text)
color bgColor  = color(26, 32, 48);
color textMain = color(235);
color textDim  = color(150);

// Grid layout
int cols = 10;
int rows;
float cellW, cellH;
float topMargin = 110;
float labelH = 18;  // room under each barbell for its date

// Barbell geometry (proportions are fractions of the barbell's total width)
float barW;                   // total barbell width, set in setup
float barThickFrac = 0.05;    // thickness of the bar
float plateXFrac   = 0.28;    // plate centre, distance from barbell centre
float plateTFrac   = 0.12;    // plate thickness
float collarTFrac  = 0.04;    // collar thickness

// Hover animation
float liftHeight = 10;    // how far the barbell rises, in pixels
float repSpeed = 0.08;    // higher = faster reps

String[] months = {"jan", "feb", "mar", "apr", "may", "jun",
                   "jul", "aug", "sep", "oct", "nov", "dec"};

class Workout implements Comparable<Workout> {
  String kind;
  float minutes;
  int month, day;
  String label;
  float hoverFrames = 0;   // how long this barbell has been hovered
  float liftWeight = 0;    // 0 = resting, 1 = fully lifting (eases in and out)

  Workout(String kind, float minutes, int month, int day, String label) {
    this.kind = kind;
    this.minutes = minutes;
    this.month = month;
    this.day = day;
    this.label = label;
  }

  public int compareTo(Workout other) {
    return (month * 100 + day) - (other.month * 100 + other.day);
  }
}

// size() with calculated values has to go in settings(), not setup().
// The window is capped to the screen so the bottom row is never cut off.
void settings() {
  int w = min(1200, displayWidth - 40);
  int h = min(900, displayHeight - 140);   // leaves room for title bar and taskbar/dock
  size(w, h);
}

void setup() {
  textAlign(CENTER);
  textSize(16);
  rectMode(CENTER);

  // Load without header mode so a BOM on the first header can't break column lookup
  Table table = loadTable("workouts.csv", "csv");

  // loadTable returns null if the file isn't in the sketch's data folder
  if (table == null) {
    loadError = true;
    return;
  }

  // Row 0 is the header row, so start at 1
  for (int i = 1; i < table.getRowCount(); i++) {
    TableRow row = table.getRow(i);

    String kind = row.getString(0);
    String lengthText = row.getString(1);
    String dateText = row.getString(2);
    if (kind == null || lengthText == null || dateText == null) {
      skipped++;
      continue;
    }

    kind = kind.replace("\uFEFF", "").trim().toLowerCase();
    dateText = dateText.trim();

    // "43m" becomes 43
    String digits = lengthText.replaceAll("[^0-9.]", "");
    float t = 0;
    if (digits.length() > 0) {
      try {
        t = Float.parseFloat(digits);
      } catch (NumberFormatException e) {
        t = 0;
      }
    }

    int[] md = parseDate(dateText);
    boolean validKind = kind.equals("chest") || kind.equals("arms") || kind.equals("legs");

    if (validKind && t > 0 && md != null) {
      workouts.add(new Workout(kind, t, md[0], md[1], dateText));
      minTime = min(minTime, t);
      maxTime = max(maxTime, t);
    } else {
      skipped++;
    }
  }

  // Chronological order (stable, so same-day workouts keep file order)
  Collections.sort(workouts);

  // Size the grid cells, then size plates to fit inside them so nothing overlaps
  rows = max(1, ceil(workouts.size() / (float) cols));
  cellW = width / (float) cols;
  cellH = (height - topMargin - 20) / rows;   // 20px bottom margin so the last row's dates stay visible
  barW = cellW - 20;                              // every barbell is the same width
  maxSize = min(cellW, cellH - labelH) - 20;      // tallest plate, with headroom to lift
  minSize = maxSize * 0.35;
}

// Parses "05-Sep" into {month (1-12), day}. Returns null if it can't.
int[] parseDate(String s) {
  String[] parts = s.split("-");
  if (parts.length != 2) return null;

  int day;
  try {
    day = Integer.parseInt(parts[0].trim());
  } catch (NumberFormatException e) {
    return null;
  }

  String m = parts[1].trim().toLowerCase();
  if (m.length() < 3) return null;
  m = m.substring(0, 3);

  for (int i = 0; i < 12; i++) {
    if (months[i].equals(m)) {
      return new int[] {i + 1, day};
    }
  }
  return null;
}

void draw() {
  background(bgColor);

  // Friendly message instead of a crash if the data file is missing
  if (loadError) {
    fill(textMain);
    textSize(16);
    text("Could not load workouts.csv.", width / 2, height / 2 - 12);
    text("Put it in this sketch's data folder and run again.", width / 2, height / 2 + 12);
    return;
  }

  int hovered = -1;

  for (int i = 0; i < workouts.size(); i++) {
    Workout w = workouts.get(i);
    int col = i % cols;
    int row = i / cols;

    float cx = col * cellW + cellW / 2;
    float cellTop = topMargin + row * cellH;
    float cy = cellTop + (cellH - labelH) / 2;
    float s = sizeFor(w.minutes);

    // Hit-test at the resting position so the barbell can't dodge the mouse
    boolean over = isOver(cx, cy, s, mouseX, mouseY);
    if (over) hovered = i;

    // Animate: ease the lift in while hovered, ease it out afterwards
    if (over) {
      w.hoverFrames += 1;
      w.liftWeight = lerp(w.liftWeight, 1, 0.2);
    } else {
      w.liftWeight = lerp(w.liftWeight, 0, 0.15);
      if (w.liftWeight < 0.01) {
        w.liftWeight = 0;
        w.hoverFrames = 0;   // next hover starts a fresh rep
      }
    }

    // One rep: smooth up, smooth back down, repeating while hovered
    float rep = (1 - cos(w.hoverFrames * repSpeed)) / 2;
    float lift = -rep * liftHeight * w.liftWeight;

    drawBarbell(w.kind, cx, cy + lift, s, barW, over);

    // Date label under the barbell
    fill(textDim);
    textSize(12);
    text(w.label, cx, cellTop + cellH - 4);
  }

  // Header
  fill(textMain);
  textSize(16);
  String msg = workouts.size() + " workouts loaded";
  if (skipped > 0) {
    msg += " (" + skipped + " rows skipped)";
  }
  text(msg, width / 2, 30);
  if (workouts.size() > 0) {
    text("Plate size = length (" + nf(minTime, 0, 0) + " to " + nf(maxTime, 0, 0) + " min)", width / 2, 55);
  }

  drawLegend();
  drawSizeKey();

  // Tooltip is drawn last so it sits on top of everything
  if (hovered >= 0) {
    cursor(HAND);
    drawTooltip(workouts.get(hovered));
  } else {
    cursor(ARROW);
  }
}

// Maps a workout length to a plate height
float sizeFor(float t) {
  if (maxTime == minTime) {
    return (minSize + maxSize) / 2;  // all workouts same length
  }
  return map(t, minTime, maxTime, minSize, maxSize);
}

// Is the point (px, py) over the barbell centred at (x, y) with plate height s?
// Counts as a hit if it's on either plate or on the bar itself.
boolean isOver(float x, float y, float s, float px, float py) {
  float dx = px - x;
  float dy = py - y;

  float plateX = barW * plateXFrac;
  float plateT = barW * plateTFrac;

  boolean onBar = abs(dx) <= barW / 2 && abs(dy) <= max(barW * barThickFrac, 3) * 0.8;
  boolean onPlate = abs(abs(dx) - plateX) <= plateT / 2 && abs(dy) <= s / 2;

  return onBar || onPlate;
}

String formatMinutes(float m) {
  if (m == floor(m)) {
    return str(int(m));
  }
  return nf(m, 0, 1);
}

String capitalize(String s) {
  return s.substring(0, 1).toUpperCase() + s.substring(1);
}

void drawTooltip(Workout w) {
  String line1 = formatMinutes(w.minutes) + " min";
  String line2 = capitalize(w.kind) + " - " + w.label;

  textSize(16);
  float w1 = textWidth(line1);
  textSize(12);
  float w2 = textWidth(line2);

  float boxW = max(w1, w2) + 20;
  float boxH = 46;

  float bx = mouseX + 14;
  float by = mouseY + 14;
  if (bx + boxW > width) bx = mouseX - 14 - boxW;
  if (by + boxH > height) by = mouseY - 14 - boxH;

  rectMode(CORNER);
  stroke(60);
  strokeWeight(1);
  fill(255, 245);
  rect(bx, by, boxW, boxH, 6);
  rectMode(CENTER);

  noStroke();
  fill(0);
  textAlign(LEFT, TOP);
  textSize(16);
  text(line1, bx + 10, by + 6);
  fill(90);
  textSize(12);
  text(line2, bx + 10, by + 28);

  // Restore defaults used elsewhere
  textAlign(CENTER, BASELINE);
  textSize(16);
}

void drawLegend() {
  float y = 85;
  float spacing = 140;
  float startX = width / 2 - spacing;
  float legendBarW = 70;

  drawBarbell("chest", startX, y, 20, legendBarW, false);
  drawBarbell("arms", startX + spacing, y, 20, legendBarW, false);
  drawBarbell("legs", startX + spacing * 2, y, 20, legendBarW, false);

  fill(textMain);
  textAlign(LEFT, CENTER);
  textSize(14);
  text("Chest", startX + 48, y);
  text("Arms", startX + spacing + 48, y);
  text("Legs", startX + spacing * 2 + 48, y);
  textAlign(CENTER, BASELINE);
  textSize(16);
}

// Size key (top left): the smallest and largest plates actually used, with their lengths.
// Drawn in grey so it reads as a scale rather than a muscle group.
void drawSizeKey() {
  if (workouts.size() == 0) return;

  float keyBarW = 70;
  float y = 66;
  float x1 = 90;
  float x2 = 210;

  fill(textMain);
  textAlign(CENTER, BASELINE);
  textSize(12);
  text("Size key", (x1 + x2) / 2, 18);

  drawKeyBarbell(x1, y, sizeFor(minTime), keyBarW);
  fill(textDim);
  textSize(12);
  text(nf(minTime, 0, 0) + " min", x1, 100);

  if (maxTime > minTime) {
    drawKeyBarbell(x2, y, sizeFor(maxTime), keyBarW);
    fill(textDim);
    text(nf(maxTime, 0, 0) + " min", x2, 100);
  }
  textSize(16);
}

// Grey barbell for the size key (same geometry as the real ones)
void drawKeyBarbell(float x, float y, float s, float bw) {
  float barThick = max(bw * barThickFrac, 3);
  float plateX = bw * plateXFrac;
  float plateT = bw * plateTFrac;

  noStroke();
  fill(120);
  rect(x, y, bw, barThick);
  fill(170);
  rect(x - plateX, y, plateT, s, 3);
  rect(x + plateX, y, plateT, s, 3);
}

// Draws a barbell centred at (x, y). s = plate height, bw = total barbell width.
// Colour of the plates shows the muscle group.
void drawBarbell(String kind, float x, float y, float s, float bw, boolean highlight) {
  float barThick = max(bw * barThickFrac, 3);
  float plateX = bw * plateXFrac;
  float plateT = bw * plateTFrac;
  float collarT = bw * collarTFrac;

  noStroke();

  // Bar (the grip section runs the full width underneath the sleeves)
  fill(120);
  rect(x, y, bw, barThick);

  // Sleeves: slightly thicker section from each plate's inner edge to the bar end
  float sleeveInner = plateX - plateT / 2;
  float sleeveW = bw / 2 - sleeveInner;
  float sleeveCx = sleeveInner + sleeveW / 2;
  fill(165);
  rect(x - sleeveCx, y, sleeveW, barThick * 1.6);
  rect(x + sleeveCx, y, sleeveW, barThick * 1.6);

  // Plates
  if (kind.equals("chest")) {
    fill(230, 80, 80);
  } else if (kind.equals("arms")) {
    fill(80, 140, 230);
  } else {
    fill(90, 190, 110);
  }
  if (highlight) {
    stroke(255);
    strokeWeight(2);
  }
  rect(x - plateX, y, plateT, s, 3);
  rect(x + plateX, y, plateT, s, 3);
  noStroke();

  // Collars, just outside each plate
  float collarCx = plateX + plateT / 2 + collarT / 2;
  fill(200);
  rect(x - collarCx, y, collarT, barThick * 2.6);
  rect(x + collarCx, y, collarT, barThick * 2.6);
}
