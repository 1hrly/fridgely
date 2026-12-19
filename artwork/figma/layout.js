const tokens = {"small": 4, "inset": 8, "itemSpacing": 12, "screenPadding": 16, "cardPadding": 16, "sectionSpacing": 24, "headerHeight": 52, "chipHeight": 36, "rowHeight": 48, "inventoryHeight": 72, "gridCardHeight": 180, "statusBannerHeight": 96, "ctaHeight": 54, "badgeWidth": 48, "amountWidth": 72, "deckHeight": 440, "scanPhotoHeight": 160, "scanMascotHeight": 120, "scanMessageHeight": 144, "inspectorHeight": 720, "cardRadius": 20, "innerRadius": 12, "pillRadius": 999};
// Only explicitly selected, named frames are resized.
async function applyLayout() {
  const api = figma.variables;
  const collections = await api.getLocalVariableCollectionsAsync();
  const group = collections.find(c => c.name === "Fridgely layout") ||
    api.createVariableCollection("Fridgely layout");
  const local = (await api.getLocalVariablesAsync("FLOAT"))
    .filter(v => v.variableCollectionId === group.id);
  const vars = {};
  for (const [name, value] of Object.entries(tokens)) {
    const variable = local.find(v => v.name === name) || api.createVariable(name, group, "FLOAT");
    variable.scopes = [name.endsWith("Radius") ? "CORNER_RADIUS" :
      /Height|Width/.test(name) ? "WIDTH_HEIGHT" : "GAP"];
    variable.setVariableCodeSyntax("iOS", "DS." + name);
    variable.setValueForMode(group.defaultModeId, value);
    vars[name] = variable;
  }
  const heights = {
    Header: vars.headerHeight, Chip: vars.chipHeight, Row: vars.rowHeight,
    Input: vars.rowHeight, Inventory: vars.inventoryHeight, Grid: vars.gridCardHeight,
    Status: vars.statusBannerHeight, CTA: vars.ctaHeight, Deck: vars.deckHeight
  };
  let count = 0;
  for (const frame of figma.currentPage.selection) {
    if (frame.type !== "FRAME" || frame.layoutMode === "NONE") continue;
    const name = frame.name;
    if (!Object.prototype.hasOwnProperty.call(heights, name) &&
        !["Screen", "Card", "Stack"].includes(name)) continue;
    const parent = frame.parent;
    if (parent && "layoutMode" in parent && parent.layoutMode !== "NONE" &&
        frame.layoutPositioning !== "ABSOLUTE") frame.layoutSizingHorizontal = "FILL";
    if (heights[name]) {
      frame.layoutSizingVertical = "FIXED";
      frame.setBoundVariable("height", heights[name]);
    }
    if (name === "Screen" || name === "Header") {
      frame.setBoundVariable("paddingLeft", vars.screenPadding);
      frame.setBoundVariable("paddingRight", vars.screenPadding);
    }
    if (name === "Screen") frame.setBoundVariable("itemSpacing", vars.sectionSpacing);
    if (name === "Stack") frame.setBoundVariable("itemSpacing", vars.itemSpacing);
    function bindRadius(value) {
      for (const corner of ["topLeftRadius", "topRightRadius", "bottomLeftRadius", "bottomRightRadius"])
        frame.setBoundVariable(corner, value);
    }
    if (["Card", "Grid", "Status", "Deck"].includes(name)) {
      for (const edge of ["paddingLeft", "paddingRight", "paddingTop", "paddingBottom"])
        frame.setBoundVariable(edge, vars.cardPadding);
      bindRadius(vars.cardRadius);
    }
    if (name === "Chip") bindRadius(vars.pillRadius);
    if (name === "CTA" || name === "Input") bindRadius(vars.innerRadius);
    count++;
  }
  figma.closePlugin("Updated Fridgely variables and " + count + " frames");
}
applyLayout().catch(error => figma.closePlugin(String(error)));
