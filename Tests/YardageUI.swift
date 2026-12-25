import XCTest

final class YardageUI: XCTestCase {
  private func saveScreenshot(_ app: XCUIApplication, name: String) {
    let image = app.screenshot()
    let attachment = XCTAttachment(screenshot: image)
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)

    let dir = URL(fileURLWithPath: "/tmp/yardage-ui-shots", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try? image.pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
  }

  @MainActor func testStartRoundHoleMapShotsAndRegistration() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-resetState", "-demoListening", "-enableDemoTap"]
    app.launch()

    let search = app.textFields["Search courses"]
    XCTAssertTrue(search.waitForExistence(timeout: 15))
    saveScreenshot(app, name: "01-StartRound")

    // Search offline directory for East Lake
    search.tap()
    search.typeText("East Lake")
    let east = app.buttons["w25587469"]
    XCTAssertTrue(east.waitForExistence(timeout: 10))
    east.tap()
    saveScreenshot(app, name: "02-CourseSearch")
    app.buttons["startRoundButton"].tap()

    // Verify Hole screen, listening toggle, and tap-to-measure
    let expandMap = app.buttons["Expand map"]
    XCTAssertTrue(expandMap.waitForExistence(timeout: 5))
    let statusBadge = app.buttons["listeningStatus"]
    XCTAssertTrue(statusBadge.exists)
    XCTAssertTrue(statusBadge.label.contains("Listening"))
    statusBadge.tap()
    XCTAssertTrue(statusBadge.label.contains("Paused"))
    statusBadge.tap()
    XCTAssertTrue(statusBadge.label.contains("Listening"))

    // Exit to Start round and open detailed Atlanta course (Holmes)
    app.buttons["roundMenuButton"].tap()
    let endRound = app.buttons["endRoundButton"]
    XCTAssertTrue(endRound.waitForExistence(timeout: 4))
    endRound.tap()
    let confirmEnd = app.sheets.buttons["End round"]
    if confirmEnd.waitForExistence(timeout: 2) {
      confirmEnd.tap()
    }
    XCTAssertTrue(search.waitForExistence(timeout: 5))
    app.buttons["w34772857"].tap()
    app.buttons["startRoundButton"].tap()
    XCTAssertTrue(expandMap.waitForExistence(timeout: 5))
    saveScreenshot(app, name: "03-HoleScreen")

    // Tap and drag on map to measure two legs
    let mapPoint = app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.42))
    mapPoint.tap()
    let clearTarget = app.buttons["Clear target"]
    XCTAssertTrue(clearTarget.waitForExistence(timeout: 3))
    let firstLeg = app.descendants(matching: .any)["From tee"].firstMatch
    let secondLeg = app.descendants(matching: .any)["To center"].firstMatch
    let oldFirst = firstLeg.label
    let oldSecond = secondLeg.label
    mapPoint.press(
      forDuration: 0.12,
      thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.36))
    )
    XCTAssertNotEqual(oldFirst, firstLeg.label)
    XCTAssertNotEqual(oldSecond, secondLeg.label)
    saveScreenshot(app, name: "04-HoleTapToMeasure")

    // Expand map and set custom pin
    expandMap.tap()
    let closeMap = app.buttons["Close map"]
    XCTAssertTrue(closeMap.waitForExistence(timeout: 4))
    app.buttons["Set pin"].tap()
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
    app.buttons["Done"].tap()
    XCTAssertTrue(app.descendants(matching: .any)["To pin"].firstMatch.exists)
    saveScreenshot(app, name: "05-ExpandedMapPin")
    closeMap.tap()
    clearTarget.tap()
    XCTAssertFalse(clearTarget.exists)

    // Manual Mark shot -> Club picker
    app.buttons["Mark shot"].tap()
    let driverPill = app.buttons["club.Driver"]
    XCTAssertTrue(driverPill.waitForExistence(timeout: 4))
    saveScreenshot(app, name: "06-ClubPicker")
    driverPill.tap()
    XCTAssertTrue(app.staticTexts["Saved Driver"].waitForExistence(timeout: 3))

    // Scorecard with Front 9 / Back 9 switch and stroke/putt steppers
    app.buttons["Scorecard"].tap()
    let hole1ScoreRow = app.buttons["scoreRow.1"]
    XCTAssertTrue(hole1ScoreRow.waitForExistence(timeout: 4))
    saveScreenshot(app, name: "07-Scorecard")
    hole1ScoreRow.tap()
    let saveScore = app.buttons["Save score"]
    XCTAssertTrue(saveScore.waitForExistence(timeout: 4))
    saveScreenshot(app, name: "08-ScoreStepperSheet")
    app.buttons["quickScore.1"].tap()
    app.buttons["Increase strokes"].tap()
    saveScore.tap()
    XCTAssertTrue(hole1ScoreRow.waitForExistence(timeout: 3))
    app.buttons["Nine, Back 9"].tap()
    XCTAssertTrue(app.buttons["scoreRow.10"].waitForExistence(timeout: 3))
    app.buttons["Back to hole"].tap()

    // Round summary, Diagnostics, Clubs and sensors, and 3-tap Registration
    app.buttons["roundMenuButton"].tap()
    let diagButton = app.buttons["sensorDiagnosticsButton"]
    XCTAssertTrue(diagButton.waitForExistence(timeout: 4))
    saveScreenshot(app, name: "09-RoundSummary")

    diagButton.tap()
    XCTAssertTrue(app.staticTexts["Sensor diagnostics"].waitForExistence(timeout: 4))
    saveScreenshot(app, name: "10-SensorDiagnostics")
    app.buttons["Done"].tap()

    app.buttons["openClubsAndSensorsButton"].tap()
    let addSensor = app.buttons["addClubSensorButton"]
    XCTAssertTrue(addSensor.waitForExistence(timeout: 4))
    saveScreenshot(app, name: "11-ClubsAndSensors")

    addSensor.tap()
    let sevenIron = app.buttons["register.7 iron"]
    XCTAssertTrue(sevenIron.waitForExistence(timeout: 4))
    saveScreenshot(app, name: "12-RegisterChooseClub")
    sevenIron.tap()

    let simTap = app.buttons["simulateSensorTapButton"]
    XCTAssertTrue(simTap.waitForExistence(timeout: 4))
    saveScreenshot(app, name: "13-RegisterCapture")
    simTap.tap()
    simTap.tap()
    simTap.tap()

    let saveSensor = app.buttons["saveSensorButton"]
    XCTAssertTrue(saveSensor.waitForExistence(timeout: 4))
    saveScreenshot(app, name: "14-RegisterConfirm")
    saveSensor.tap()

    XCTAssertTrue(app.staticTexts["Sensor registered"].waitForExistence(timeout: 4))
    app.buttons["Done"].tap()
  }

  @MainActor func testShotHeardPendingBannerAndWeakGPS() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-resetState", "-demoListening", "-demoTeeShot", "-demoShotHeard", "-demoWeakGPS",
    ]
    app.launch()

    let start = app.buttons["startRoundButton"]
    XCTAssertTrue(start.waitForExistence(timeout: 15))
    app.buttons["w34772857"].tap()
    start.tap()

    let heardClub = app.staticTexts["heardClubTitle"]
    XCTAssertTrue(heardClub.waitForExistence(timeout: 6))
    XCTAssertEqual(heardClub.label, "7 iron")
    saveScreenshot(app, name: "15-ShotHeardHighConfidence")

    // Defer Shot heard sheet so it stays pending (never saved automatically)
    app.buttons["deferShotButton"].tap()
    let reviewBtn = app.buttons["reviewPendingShotButton"]
    XCTAssertTrue(reviewBtn.waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["locationApproximateLabel"].exists)
    saveScreenshot(app, name: "16-PendingBannerAndWeakGPS")

    reviewBtn.tap()
    let saveShot = app.buttons["Save shot"]
    XCTAssertTrue(saveShot.waitForExistence(timeout: 4))
    saveShot.tap()
    XCTAssertTrue(app.staticTexts["Saved 7 iron"].waitForExistence(timeout: 3))
    saveScreenshot(app, name: "18-HoleShotTrail")
  }

  @MainActor func testSensorEngineAndPendingRecovery() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-resetState", "-demoListening", "-seedDemoBag", "-replayImpact"]
    app.launch()
    let start = app.buttons["startRoundButton"]
    XCTAssertTrue(start.waitForExistence(timeout: 15))
    app.buttons["Clubs and sensors"].tap()
    let test = app.buttons["Test"]
    XCTAssertTrue(test.waitForExistence(timeout: 5), app.debugDescription)
    test.tap()
    let hit = app.descendants(matching: .any).matching(
      NSPredicate(format: "label CONTAINS 'Last test' AND label CONTAINS '7 iron'")
    ).firstMatch
    XCTAssertTrue(hit.waitForExistence(timeout: 5))
    saveScreenshot(app, name: "19-TestHit")
    app.buttons["Stop"].tap()
    app.buttons["Done"].tap()
    app.buttons["w34772857"].tap()
    start.tap()
    let club = app.staticTexts["heardClubTitle"]
    XCTAssertTrue(club.waitForExistence(timeout: 5))
    XCTAssertEqual(club.label, "7 iron")
    XCTAssertTrue(app.staticTexts["No reliable GPS position"].exists)
    app.buttons["deferShotButton"].tap()
    let review = app.buttons["reviewPendingShotButton"]
    XCTAssertTrue(review.waitForExistence(timeout: 5))
    app.terminate()
    app.launchArguments = ["-demoListening"]
    app.launch()
    XCTAssertTrue(start.waitForExistence(timeout: 15))
    app.buttons["w34772857"].tap()
    start.tap()
    XCTAssertTrue(review.waitForExistence(timeout: 5))
    review.tap()
    XCTAssertTrue(club.waitForExistence(timeout: 5))
    app.buttons["Not a shot"].tap()
    XCTAssertTrue(review.waitForNonExistence(timeout: 4))
  }

  @MainActor func testUncertainShotHeardChoice() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-resetState", "-demoListening", "-demoUncertainShot"]
    app.launch()

    let start = app.buttons["startRoundButton"]
    XCTAssertTrue(start.waitForExistence(timeout: 15))
    app.buttons["w34772857"].tap()
    start.tap()

    let choice = app.buttons["Save shot with 8 iron"]
    XCTAssertTrue(choice.waitForExistence(timeout: 6))
    saveScreenshot(app, name: "17-ShotHeardUncertain")
    choice.tap()
    XCTAssertTrue(app.staticTexts["Saved 8 iron"].waitForExistence(timeout: 3))
  }
  @MainActor func testGameAndReplay() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-resetState", "-demoListening"]
    app.launchEnvironment["YARDAGE_FIXTURE"] = """
      {"version":1,"windows":[],"clubs":[{"id":"driver","name":"Driver","retired":false,"smart":221,"low":205,"high":240}],"rounds":[{"id":"a","course":"Test Links","courseID":"abc","time":1740000000,"excluded":false,"score":4,"par":4,"holes":[{"number":1,"par":4,"score":4,"putts":2,"gir":true,"fairway":true,"pin":[33.701,-84.4],"shots":[
      {"number":1,"club":"Driver","clubID":"driver","penalties":0,"recovery":false,"skill":"driving","lie":"tee","start":[33.698,-84.399],"end":[33.6999,-84.4],"yards":239,"sg":0.1},
      {"number":2,"club":"7 iron","penalties":0,"recovery":false,"skill":"approach","lie":"fairway","start":[33.6999,-84.4],"end":[33.7011,-84.4],"yards":144,"sg":-0.2},
      {"number":3,"club":"Putter","penalties":0,"recovery":false,"skill":"putting","lie":"green","yards":10,"sg":0.1},
      {"number":4,"club":"Putter","penalties":0,"recovery":false,"skill":"putting","lie":"green","yards":2,"sg":0.0}
      ]}]}]}
      """
    app.launch()
    XCTAssertTrue(app.buttons["myGame"].waitForExistence(timeout: 15))
    app.buttons["myGame"].tap()
    XCTAssertTrue(app.buttons["skill.approach"].waitForExistence(timeout: 6))
    saveScreenshot(app, name: "20-Player")
    app.buttons["skill.approach"].tap()
    XCTAssertTrue(app.navigationBars["Skill breakdown"].waitForExistence(timeout: 5))
    app.navigationBars.buttons.firstMatch.tap()
    app.buttons["My game, Clubs"].tap()
    XCTAssertTrue(app.buttons["equipment.driver"].waitForExistence(timeout: 5))
    app.buttons["Club view, Measured"].tap()
    app.buttons["Last 10"].tap()
    app.buttons["Club view, Performance"].tap()
    app.buttons["Last 25"].tap()
    saveScreenshot(app, name: "31-Performance")
    app.buttons["My game, Courses"].tap()
    XCTAssertTrue(
      app.buttons.matching(NSPredicate(format: "label CONTAINS 'Test Links'")).firstMatch
        .waitForExistence(timeout: 4))
    app.buttons["My game, Rounds"].tap()
    XCTAssertTrue(app.buttons["historyRound"].waitForExistence(timeout: 4))
    app.buttons["historyRound"].tap()
    XCTAssertTrue(app.buttons["reviewHole.1"].waitForExistence(timeout: 5))
    app.swipeUp()
    saveScreenshot(app, name: "21-Review")
    XCTAssertTrue(app.buttons["Next shot"].exists)
    app.buttons["Next shot"].tap()
    app.buttons["Replay speed 1x"].tap()
    XCTAssertTrue(app.buttons["Replay speed 2x"].exists)
  }

  @MainActor func testPauseAndResume() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-resetState", "-demoListening"]
    app.launch()
    let start = app.buttons["startRoundButton"]
    XCTAssertTrue(start.waitForExistence(timeout: 15))
    start.tap()
    app.buttons["Next hole"].tap()
    app.buttons["Expand map"].tap()
    XCTAssertTrue(app.buttons["shotStrategy"].waitForExistence(timeout: 4))
    app.buttons["shotStrategy"].tap()
    saveScreenshot(app, name: "22-Strategy")
    app.buttons["Done"].tap()
    app.buttons["Close map"].tap()
    app.buttons["roundMenuButton"].tap()
    app.buttons["pauseRound"].tap()
    XCTAssertTrue(start.waitForExistence(timeout: 4))
    XCTAssertTrue(start.label.contains("Resume"))
    start.tap()
    XCTAssertTrue(app.buttons["Previous hole"].waitForExistence(timeout: 4))
    XCTAssertTrue(app.buttons["Previous hole"].isEnabled)
  }

  @MainActor func testBacklogComponentGalleryAnd18BirdiesTransfer() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-resetState", "-showComponentGallery", "-demoSensorsOff"]
    app.launch()

    let title = app.staticTexts["Backlog UI"]
    XCTAssertTrue(title.waitForExistence(timeout: 15))
    saveScreenshot(app, name: "20-BacklogPreRound")

    app.buttons["galleryTab.On-course"].tap()
    let greenOverride = app.buttons["captureGreenOverrideButton"]
    if !greenOverride.isHittable { app.swipeUp() }
    XCTAssertTrue(greenOverride.waitForExistence(timeout: 4))
    greenOverride.tap()
    XCTAssertTrue(app.buttons["undoGreenOverrideButton"].waitForExistence(timeout: 3))
    saveScreenshot(app, name: "21-BacklogOnCourse")

    app.buttons["galleryTab.Shots & score"].tap()
    let holeOut = app.buttons["markHoleOutButton"]
    XCTAssertTrue(holeOut.waitForExistence(timeout: 4))
    holeOut.tap()
    XCTAssertTrue(app.buttons["undoActionButton"].waitForExistence(timeout: 3))
    saveScreenshot(app, name: "22-BacklogShotsAndScore")

    app.buttons["galleryTab.Clubs & lab"].tap()
    XCTAssertTrue(app.staticTexts["Club gapping, specs & archive"].waitForExistence(timeout: 4))
    saveScreenshot(app, name: "23-BacklogClubsGapping")
    app.swipeUp()
    let strikeBtn = app.buttons["labelTrial.Ball strike"]
    XCTAssertTrue(strikeBtn.waitForExistence(timeout: 4))
    strikeBtn.tap()
    saveScreenshot(app, name: "23b-BacklogStrikeLabeler")

    app.buttons["galleryTab.Review"].tap()
    XCTAssertTrue(app.staticTexts["Player goal & strokes gained"].waitForExistence(timeout: 4))
    saveScreenshot(app, name: "24-BacklogReview")
    app.swipeUp()
    saveScreenshot(app, name: "24b-BacklogDispersionReplay")

    app.buttons["galleryTab.18Birdies"].tap()
    let copyBtn = app.buttons["copy18BirdiesButton"]
    XCTAssertTrue(copyBtn.waitForExistence(timeout: 4))
    copyBtn.tap()
    XCTAssertTrue(app.buttons["Copied grid"].waitForExistence(timeout: 3))
    saveScreenshot(app, name: "25-Backlog18BirdiesAndHealth")

    app.buttons["closeBacklogGalleryButton"].tap()

    // Also verify live 18Birdies transfer sheet inside Round summary
    let start = app.buttons["startRoundButton"]
    XCTAssertTrue(start.waitForExistence(timeout: 5))
    app.buttons["w34772857"].tap()
    start.tap()

    let menu = app.buttons["roundMenuButton"]
    XCTAssertTrue(menu.waitForExistence(timeout: 5))
    menu.tap()

    let transferRow = app.buttons["open18BirdiesTransferButton"]
    XCTAssertTrue(transferRow.waitForExistence(timeout: 4))
    transferRow.tap()
    XCTAssertTrue(app.staticTexts["18Birdies transfer"].waitForExistence(timeout: 4))
    saveScreenshot(app, name: "26-Live18BirdiesSheet")
  }

  @MainActor func testCardReviewAndCorrection() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-resetState", "-demoSensorsOff"]
    app.launch()
    let start = app.buttons["startRoundButton"]
    XCTAssertTrue(start.waitForExistence(timeout: 15))
    start.tap()
    app.buttons["Mark shot"].tap()
    app.buttons["club.Driver"].tap()
    app.buttons["roundMenuButton"].tap()
    app.buttons["endRoundButton"].tap()
    let use = app.buttons["acceptLog.1"]
    XCTAssertTrue(use.waitForExistence(timeout: 5))
    saveScreenshot(app, name: "27-CheckCard")
    use.tap()
    app.buttons["finishReviewed"].tap()
    app.buttons["Finish round"].tap()
    XCTAssertTrue(start.waitForExistence(timeout: 6))
    app.buttons["myGame"].tap()
    app.buttons["My game, Rounds"].tap()
    app.buttons["historyRound"].firstMatch.tap()
    let reopen = app.buttons["reopenRound"]
    if !reopen.isHittable { app.swipeUp() }
    reopen.tap()
    app.buttons["Reopen round"].tap()
    app.buttons["Done"].firstMatch.tap()
    XCTAssertTrue(start.waitForExistence(timeout: 6))
    XCTAssertTrue(start.label.contains("Resume"))
    saveScreenshot(app, name: "28-Correction")
  }

  @MainActor func testPersonalModel() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-resetState", "-demoListening"]
    let rounds = (0..<25).map { n in
      """
      {"id":"r\(n)","course":"Sample Links","courseID":"c","time":\(1_730_000_000 + n*86400),"excluded":false,"score":1,"par":3,"holes":[{"number":1,"par":3,"score":1,"putts":0,"pin":[33.701,-84.4],"shots":[{"number":1,"club":"PW","penalties":0,"recovery":false,"skill":"approach","lie":"tee","start":[33.700,-84.4],"end":[33.701,-84.4]}]}]}
      """
    }.joined(separator: ",")
    app.launchEnvironment["YARDAGE_FIXTURE"] = """
      {"version":1,"windows":[],"clubs":[],"rounds":[\(rounds)]}
      """
    app.launch()
    app.buttons["myGame"].tap()
    let card = app.buttons["modelCheck"]
    XCTAssertTrue(card.waitForExistence(timeout: 6))
    if !card.isHittable { app.swipeUp() }
    card.tap()
    XCTAssertTrue(app.navigationBars["Personal model"].waitForExistence(timeout: 5))
    saveScreenshot(app, name: "29-ModelCheck")
    XCTAssertTrue(app.staticTexts["10 of 10 shots"].waitForExistence(timeout: 3))
  }

  @MainActor func testFavoritesWarmupAndUndo() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-resetState", "-demoSensorsOff"]
    app.launch()
    let heart = app.buttons["favorite.w34772909"]
    XCTAssertTrue(heart.waitForExistence(timeout: 12))
    heart.tap()
    app.buttons["Saved"].tap()
    XCTAssertTrue(app.buttons["w34772909"].exists)
    XCTAssertFalse(app.buttons["w34772857"].exists)
    app.buttons["w34772909"].tap()
    app.buttons["warmup"].tap()
    app.buttons["Warm-up duration, 15 min"].tap()
    saveScreenshot(app, name: "32-Warmup")
    app.buttons["Done"].tap()
    app.buttons["startingHole"].tap()
    app.buttons["Hole 2"].tap()
    app.buttons["startRoundButton"].tap()
    XCTAssertTrue(app.buttons["holeTitleButton"].label.contains("Hole 2"))
    XCTAssertFalse(app.buttons["Previous hole"].isEnabled)
    app.buttons["Mark shot"].tap()
    let lie = app.buttons["lie.tee"]
    lie.tap()
    XCTAssertTrue(lie.isSelected)
    lie.tap()
    XCTAssertFalse(lie.isSelected)
    app.buttons["club.Driver"].tap()
    let undo = app.buttons["undoActionButton"]
    XCTAssertTrue(undo.waitForExistence(timeout: 3))
    undo.tap()
    XCTAssertTrue(undo.waitForNonExistence(timeout: 3))
    app.buttons["roundMenuButton"].tap()
    app.buttons["pauseRound"].tap()
    app.buttons["myGame"].tap()
    app.buttons["practiceGoal"].tap()
    app.buttons["saveGoal"].tap()
    XCTAssertTrue(app.buttons["practiceGoal"].waitForExistence(timeout: 4))
    saveScreenshot(app, name: "33-PracticeGoal")
  }
}
