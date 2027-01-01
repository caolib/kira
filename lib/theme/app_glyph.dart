import 'package:flutter/widgets.dart';

/// 默认与漫绘共用的 Tabler Icons（@tabler/icons-webfont 3.65.0，MIT）。
abstract final class AppGlyph {
  static const _family = 'KiraTabler';
  static const about = IconData(0xeac5, fontFamily: _family);
  static const accessKey = IconData(0xeac7, fontFamily: _family);
  static const accountCircleOutlined = IconData(0xef68, fontFamily: _family);
  static const add = IconData(0xeb0b, fontFamily: _family);
  static const addCommentOutlined = IconData(0xec9a, fontFamily: _family);
  static const alarm = IconData(0xea04, fontFamily: _family);
  static const alarmFilled = IconData(0xf709, fontFamily: _family);
  static const altRouteRounded = IconData(0xeb17, fontFamily: _family);
  static const android = IconData(0xec16, fontFamily: _family);
  static const appearance = IconData(0xeb01, fontFamily: _family);
  static const arrowDown = descending;
  static const arrowDownLeft = IconData(0xea13, fontFamily: _family);
  static const arrowDownRight = IconData(0xea15, fontFamily: _family);
  static const arrowDropDown = IconData(0xfb2a, fontFamily: _family);
  static const arrowRightAltRounded = IconData(
    0xea1f,
    fontFamily: _family,
    matchTextDirection: true,
  );
  static const arrowUp = ascending;
  static const arrowUpLeft = IconData(0xea22, fontFamily: _family);
  static const arrowUpRight = IconData(0xea24, fontFamily: _family);
  static const ascending = IconData(0xea25, fontFamily: _family);
  static const autoFixHigh = IconData(0xebcb, fontFamily: _family);
  static const back = IconData(
    0xea19,
    fontFamily: _family,
    matchTextDirection: true,
  );
  static const backup = IconData(0xea75, fontFamily: _family);
  static const batteryCharging = IconData(0xea33, fontFamily: _family);
  static const batteryEmpty = IconData(0xea34, fontFamily: _family);
  static const batteryFull = IconData(0xea32, fontFamily: _family);
  static const batteryHalf = IconData(0xea30, fontFamily: _family);
  static const batteryHigh = IconData(0xea31, fontFamily: _family);
  static const batteryLow = IconData(0xea2f, fontFamily: _family);
  static const blockOutlined = IconData(0xea2e, fontFamily: _family);
  static const bolt = IconData(0xea38, fontFamily: _family);
  static const bookmarkAdd = IconData(0xfa60, fontFamily: _family);
  static const bookmarkAdded = IconData(0x103ee, fontFamily: _family);
  static const bookmarkFilled = chapterMarker;
  static const bookmarks = IconData(0xea3a, fontFamily: _family);
  static const brightnessLowOutlined = IconData(0xeb7d, fontFamily: _family);
  static const brokenCover = IconData(0xecf6, fontFamily: _family);
  static const browsed = history;
  static const bugReportOutlined = IconData(0xea48, fontFamily: _family);
  static const businessOutlined = IconData(0xea4f, fontFamily: _family);
  static const calendar = IconData(0xfd2f, fontFamily: _family);
  static const callSplitOutlined = IconData(0xedb5, fontFamily: _family);
  static const campaignOutlined = IconData(0xed61, fontFamily: _family);
  static const caughtUp = checkCircle;
  static const cellular = IconData(0xeccb, fontFamily: _family);
  static const chapterMarker = IconData(0xfa88, fontFamily: _family);
  static const chatBubble = IconData(0xfecf, fontFamily: _family);
  static const chatBubbleOutline = IconData(0xeaed, fontFamily: _family);
  static const check = IconData(0xea5e, fontFamily: _family);
  static const checkCircle = IconData(0xea67, fontFamily: _family);
  static const checkCircleFilled = IconData(0xf704, fontFamily: _family);
  static const checked = IconData(0xeb28, fontFamily: _family);
  static const checklist = IconData(0xf074, fontFamily: _family);
  static const chevronLeftRounded = IconData(
    0xea60,
    fontFamily: _family,
    matchTextDirection: true,
  );
  static const circle = IconData(0xea6b, fontFamily: _family);
  static const cleaningServicesRounded = IconData(0xebb8, fontFamily: _family);
  static const clearAll = IconData(0xf009, fontFamily: _family);
  static const close = IconData(0xeb55, fontFamily: _family);
  static const cloudDoneOutlined = IconData(0xf84d, fontFamily: _family);
  static const cloudDownloadOutlined = IconData(0xea71, fontFamily: _family);
  static const cloudOff = IconData(0xed3e, fontFamily: _family);
  static const cloudOutlined = IconData(0xea76, fontFamily: _family);
  static const collapse = IconData(0xea62, fontFamily: _family);
  static const collectionsOutlined = IconData(0xfd4a, fontFamily: _family);
  static const colorizeRounded = IconData(0xebe6, fontFamily: _family);
  static const comic = IconData(0xea39, fontFamily: _family);
  static const comicSelected = IconData(0xfa87, fontFamily: _family);
  static const commentOutlined = IconData(0xeaef, fontFamily: _family);
  static const comments = IconData(0xeb6c, fontFamily: _family);
  static const contentPasteSearchRounded = IconData(
    0x10098,
    fontFamily: _family,
  );
  static const contrastRounded = IconData(0xec4e, fontFamily: _family);
  static const copyText = IconData(0xea7a, fontFamily: _family);
  static const copyrightOutlined = IconData(0xea7b, fontFamily: _family);
  static const cover = novel;
  static const dangerousOutlined = IconData(0xea6a, fontFamily: _family);
  static const dashboardOutlined = IconData(0xf02c, fontFamily: _family);
  static const delete = IconData(0xeb41, fontFamily: _family);
  static const deleteSweepOutlined = IconData(0xef88, fontFamily: _family);
  static const descending = IconData(0xea16, fontFamily: _family);
  static const descriptionOutlined = IconData(0xeaa2, fontFamily: _family);
  static const deselect = IconData(0xf9f3, fontFamily: _family);
  static const desktop = IconData(0xea89, fontFamily: _family);
  static const download = IconData(0xea96, fontFamily: _family);
  static const downloadCenter = IconData(0xf6f4, fontFamily: _family);
  static const downloadDone = checkCircle;
  static const downloadingOutlined = IconData(0xf6f9, fontFamily: _family);
  static const dragHandle = IconData(0xec00, fontFamily: _family);
  static const editNote = IconData(0xf1ec, fontFamily: _family);
  static const editOutlined = IconData(0xeb04, fontFamily: _family);
  static const errorOutline = IconData(0xea05, fontFamily: _family);
  static const exitToAppRounded = IconData(
    0xeba8,
    fontFamily: _family,
    matchTextDirection: true,
  );
  static const expand = IconData(0xea5f, fontFamily: _family);
  static const extensionOutlined = IconData(0xeb10, fontFamily: _family);
  static const factCheckOutlined = IconData(0xea6c, fontFamily: _family);
  static const feedbackOutlined = IconData(0xec9b, fontFamily: _family);
  static const fileOpenOutlined = IconData(0xedea, fontFamily: _family);
  static const filter = IconData(0xeaa5, fontFamily: _family);
  static const finished = IconData(0xebaa, fontFamily: _family);
  static const flagOutlined = IconData(0xeaa6, fontFamily: _family);
  static const focus = IconData(0xebd3, fontFamily: _family);
  static const folderOpen = IconData(0xfaf7, fontFamily: _family);
  static const folderOutlined = IconData(0xeaad, fontFamily: _family);
  static const fontDownloadOutlined = IconData(0xebc5, fontFamily: _family);
  static const gavelOutlined = IconData(0xef90, fontFamily: _family);
  static const gear = IconData(0xeb20, fontFamily: _family);
  static const gridView = IconData(0xedba, fontFamily: _family);
  static const headphones = IconData(0xeabd, fontFamily: _family);
  static const heart = IconData(0xeabe, fontFamily: _family);
  static const heartFilled = IconData(0xf67c, fontFamily: _family);
  static const heat = IconData(0xec2c, fontFamily: _family);
  static const helpOutline = IconData(0xf91d, fontFamily: _family);
  static const history = IconData(0xebea, fontFamily: _family);
  static const historyEduRounded = IconData(0xef08, fontFamily: _family);
  static const image = IconData(0xeb0a, fontFamily: _family);
  static const importBooks = IconData(0xfd4b, fontFamily: _family);
  static const insertDriveFile = IconData(0xeaa4, fontFamily: _family);
  static const insightsRounded = IconData(0xea5c, fontFamily: _family);
  static const inventory2Outlined = IconData(0xea45, fontFamily: _family);
  static const keyOffOutlined = IconData(0xf14b, fontFamily: _family);
  static const lanOutlined = IconData(0xeb9d, fontFamily: _family);
  static const laptopMac = IconData(0xeb64, fontFamily: _family);
  static const layersOutlined = IconData(0xeef7, fontFamily: _family);
  static const layoutColumns = IconData(0xead4, fontFamily: _family);
  static const libraryBooksOutlined = IconData(0xeff2, fontFamily: _family);
  static const lightbulbOutline = IconData(0xea51, fontFamily: _family);
  static const link = IconData(0xeade, fontFamily: _family);
  static const listItems = IconData(0xeb6b, fontFamily: _family);
  static const locate = IconData(0xecef, fontFamily: _family);
  static const locateOff = IconData(0xf10e, fontFamily: _family);
  static const lockOutline = IconData(0xeae2, fontFamily: _family);
  static const lockResetOutlined = IconData(0xeae1, fontFamily: _family);
  static const login = IconData(
    0xeba7,
    fontFamily: _family,
    matchTextDirection: true,
  );
  static const maximize = IconData(0xeaea, fontFamily: _family);
  static const mergeOutlined = IconData(0xedaf, fontFamily: _family);
  static const minimize = IconData(0xeaf1, fontFamily: _family);
  static const monitorHeartOutlined = IconData(0xf0db, fontFamily: _family);
  static const more = IconData(
    0xea61,
    fontFamily: _family,
    matchTextDirection: true,
  );
  static const moreHorizRounded = IconData(0xea95, fontFamily: _family);
  static const motionPhotosOffOutlined = IconData(0x10294, fontFamily: _family);
  static const network = IconData(0xeb1f, fontFamily: _family);
  static const next = IconData(0xf694, fontFamily: _family);
  static const noResults = IconData(0xf19c, fontFamily: _family);
  static const notices = IconData(0xed07, fontFamily: _family);
  static const notifications = IconData(0xea35, fontFamily: _family);
  static const novel = IconData(0xefc5, fontFamily: _family);
  static const novelSelected = IconData(0x10544, fontFamily: _family);
  static const openBook = comic;
  static const openInNew = IconData(0xea99, fontFamily: _family);
  static const passwordRounded = IconData(0xf4ca, fontFamily: _family);
  static const pauseCircleFilled = IconData(0x1052e, fontFamily: _family);
  static const pauseCircleOutline = IconData(0x102be, fontFamily: _family);
  static const pauseRounded = IconData(0xed45, fontFamily: _family);
  static const personAddAlt1 = IconData(0xeb4b, fontFamily: _family);
  static const phone = IconData(0xea8a, fontFamily: _family);
  static const play = IconData(0xf691, fontFamily: _family);
  static const playCircle = IconData(0x102bd, fontFamily: _family);
  static const playCircleFilled = IconData(0x1052d, fontFamily: _family);
  static const powerSettingsNewRounded = IconData(0xeb0d, fontFamily: _family);
  static const priorityHighRounded = IconData(0xefb4, fontFamily: _family);
  static const profile = IconData(0xeb4d, fontFamily: _family);
  static const profileSelected = IconData(0xfd19, fontFamily: _family);
  static const psychologyAltOutlined = IconData(0xf59f, fontFamily: _family);
  static const pushPin = IconData(0xf68d, fontFamily: _family);
  static const radioChecked = IconData(0xefb1, fontFamily: _family);
  static const ranking = IconData(0xeb45, fontFamily: _family);
  static const readingFocus = IconData(0xf1ff, fontFamily: _family);
  static const recent = IconData(0xea70, fontFamily: _family);
  static const recommended = IconData(0xf6d7, fontFamily: _family);
  static const refresh = IconData(0xeb13, fontFamily: _family);
  static const region = IconData(0xeb54, fontFamily: _family);
  static const removeCircleOutline = IconData(0xea68, fontFamily: _family);
  static const reply = IconData(
    0xeb77,
    fontFamily: _family,
    matchTextDirection: true,
  );
  static const reportGmailerrorredRounded = IconData(
    0xecc6,
    fontFamily: _family,
  );
  static const reset = IconData(0xebb4, fontFamily: _family);
  static const rotateLeft = IconData(0xeb16, fontFamily: _family);
  static const rotateRight = IconData(0xeb15, fontFamily: _family);
  static const saveImage = IconData(0xf35f, fontFamily: _family);
  static const saveOutlined = IconData(0xeb62, fontFamily: _family);
  static const scienceOutlined = IconData(0xebd2, fontFamily: _family);
  static const search = IconData(0xfdaa, fontFamily: _family);
  static const searchSelected = IconData(0x101cb, fontFamily: _family);
  static const selectAll = IconData(0xf9f7, fontFamily: _family);
  static const send = IconData(
    0xeb1e,
    fontFamily: _family,
    matchTextDirection: true,
  );
  static const settings = IconData(0xec38, fontFamily: _family);
  static const settingsBrightness = IconData(0xee1a, fontFamily: _family);
  static const share = IconData(0xeb21, fontFamily: _family);
  static const shieldOutlined = IconData(0xeb24, fontFamily: _family);
  static const skipNextOutlined = IconData(
    0xed49,
    fontFamily: _family,
    matchTextDirection: true,
  );
  static const skipNextRounded = IconData(
    0xf694,
    fontFamily: _family,
    matchTextDirection: true,
  );
  static const skipPrevious = IconData(
    0xf693,
    fontFamily: _family,
    matchTextDirection: true,
  );
  static const skipPreviousOutlined = IconData(
    0xed48,
    fontFamily: _family,
    matchTextDirection: true,
  );
  static const smartToyOutlined = IconData(0xf00b, fontFamily: _family);
  static const sort = IconData(0xeb5a, fontFamily: _family);
  static const stats = IconData(0xea59, fontFamily: _family);
  static const stop = IconData(0xf695, fontFamily: _family);
  static const stopCircle = IconData(0x102bc, fontFamily: _family);
  static const storageRounded = IconData(0xea88, fontFamily: _family);
  static const styleOutlined = IconData(0xf510, fontFamily: _family);
  static const subject = IconData(0xea09, fontFamily: _family);
  static const summarizeOutlined = IconData(0xf028, fontFamily: _family);
  static const swipeOutlined = IconData(0xef50, fontFamily: _family);
  static const switchAccountOutlined = IconData(0xebf2, fontFamily: _family);
  static const switchSource = IconData(0xedb0, fontFamily: _family);
  static const systemUpdateAlt = IconData(0xf864, fontFamily: _family);
  static const tag = IconData(0x10096, fontFamily: _family);
  static const tap = IconData(0xef4f, fontFamily: _family);
  static const textFields = IconData(0xf2b1, fontFamily: _family);
  static const toolbar = IconData(0xead3, fontFamily: _family);
  static const topics = IconData(0xeaae, fontFamily: _family);
  static const unchecked = IconData(0xeb2c, fontFamily: _family);
  static const updated = IconData(0xf7ca, fontFamily: _family);
  static const viewAgendaOutlined = IconData(0xead8, fontFamily: _family);
  static const viewCarouselOutlined = IconData(0xf659, fontFamily: _family);
  static const viewList = IconData(0xef40, fontFamily: _family);
  static const visibility = IconData(0xea9a, fontFamily: _family);
  static const visibilityOff = IconData(0xecf0, fontFamily: _family);
  static const voiceFemale = IconData(0xec86, fontFamily: _family);
  static const voiceMale = IconData(0xec80, fontFamily: _family);
  static const warning = IconData(0xea06, fontFamily: _family);
  static const wifi = IconData(0xeb52, fontFamily: _family);
  static const wifiOff = IconData(0xecfa, fontFamily: _family);
}
