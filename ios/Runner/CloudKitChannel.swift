import CloudKit
import Flutter
import UIKit

/// Native side of `lib/infrastructure/sync/cloudkit_sync_transport.dart`.
///
/// Copied from VeraLume's `CloudKitChannel.swift` (repository `pas`), which
/// has run on real devices, with only the container identifier and channel
/// name changed. Keep the two in step: a fix found in one almost certainly
/// applies to the other.
///
/// **Record identity across the platform-channel boundary**: a bare
/// `CKRecord.recordChangeTag` string is not enough to safely re-save a
/// record later (the SDK's own optimistic-concurrency check needs the
/// full `CKRecord` object's internal system-fields state, not just that
/// one string) — every `changeTag` this channel ever sends to Dart is
/// actually a base64-encoded `encodeSystemFields` archive
/// (`recordSystemFieldsData`/`record(fromSystemFieldsData:)` below), and
/// every `changeTag` Dart sends back is decoded the same way to
/// reconstruct a real `CKRecord` shell before saving. Dart-side code
/// never inspects this string's contents — it is a pure opaque
/// round-trip value, exactly as `SyncRecord.changeTag`'s own Dart doc
/// comment already states.
class CloudKitChannel: NSObject {
  /// Must match `Runner.entitlements`' own
  /// `com.apple.developer.icloud-container-identifiers` entry exactly —
  /// CloudKit fails every request at the OS level otherwise.
  private static let containerIdentifier = "iCloud.com.xaleth.aurum"

  private let container: CKContainer
  private var channel: FlutterMethodChannel?

  /// Whose inventory this device syncs. nil: the user's own, in their
  /// private database. Otherwise the owner of a shared inventory this user
  /// joined, whose zone is reached through the shared database. Set by Dart
  /// (`setTarget`) before every sync run; never stored here.
  private var sharedOwnerName: String?

  private var database: CKDatabase {
    sharedOwnerName == nil ? container.privateCloudDatabase : container.sharedCloudDatabase
  }

  /// A share accepted from an invitation, waiting for Dart to take it
  /// (`takeAcceptedShare`). Kept until taken, so an invitation opened on a
  /// cold launch, before Dart is listening, is not lost.
  private var acceptedShare: [String: Any?]?

  /// The sharing screen currently shown, held so its delegate stays alive.
  private var sharingController: UICloudSharingController?

  /// Zones this session has already confirmed exist — `CKModifyRecordZonesOperation`
  /// treats saving an already-existing zone as a cheap no-op success, so
  /// this cache exists purely to skip the round-trip on every single
  /// call once a zone is known-good, not because a repeat save would be
  /// incorrect.
  private var ensuredZoneNames: Set<String> = []

  init(messenger: FlutterBinaryMessenger) {
    self.container = CKContainer(identifier: Self.containerIdentifier)
    super.init()

    let channel = FlutterMethodChannel(name: "com.xaleth.aurum/cloudkit", binaryMessenger: messenger)
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      let args = call.arguments as? [String: Any?]
      switch call.method {
      case "accountStatus":
        self.accountStatus(result: result)
      case "fetchStableAccountId":
        self.fetchStableAccountId(result: result)
      case "saveRecords":
        let zoneName = args?["zoneName"] as? String ?? ""
        let records = args?["records"] as? [[String: Any?]] ?? []
        self.saveRecords(zoneName: zoneName, records: records, result: result)
      case "deleteRecords":
        let zoneName = args?["zoneName"] as? String ?? ""
        let recordNames = args?["recordNames"] as? [String] ?? []
        self.deleteRecords(zoneName: zoneName, recordNames: recordNames, result: result)
      case "fetchChanges":
        let zoneName = args?["zoneName"] as? String ?? ""
        let changeToken = args?["changeToken"] as? String
        self.fetchChanges(zoneName: zoneName, changeToken: changeToken, result: result)
      case "setTarget":
        self.sharedOwnerName = args?["ownerName"] as? String
        result(nil)
      case "shareStatus":
        let zoneName = args?["zoneName"] as? String ?? ""
        self.shareStatus(zoneName: zoneName, result: result)
      case "presentShare":
        let zoneName = args?["zoneName"] as? String ?? ""
        let title = args?["title"] as? String ?? ""
        self.presentShare(zoneName: zoneName, title: title, result: result)
      case "leaveShare":
        let zoneName = args?["zoneName"] as? String ?? ""
        self.leaveShare(zoneName: zoneName, result: result)
      case "takeAcceptedShare":
        result(self.acceptedShare)
        self.acceptedShare = nil
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // MARK: - Account status

  private func accountStatus(result: @escaping FlutterResult) {
    container.accountStatus { status, _ in
      DispatchQueue.main.async {
        result(Self.statusString(for: status))
      }
    }
  }

  private static func statusString(for status: CKAccountStatus) -> String {
    switch status {
    case .available: return "available"
    case .noAccount: return "noAccount"
    case .restricted: return "restricted"
    case .temporarilyUnavailable: return "temporarilyUnavailable"
    case .couldNotDetermine: return "couldNotDetermine"
    @unknown default: return "couldNotDetermine"
    }
  }

  /// A stable identifier for the iCloud account signed into this device --
  /// used to share AI usage quota across every device signed into the same
  /// account (real-device QA follow-up, direct founder report: quota
  /// showing different values on iPhone vs. iPad despite both being on the
  /// same iCloud account and the same Pro subscription). Unlike the
  /// per-device random UUID `stable_app_user_id.dart` otherwise falls back
  /// to (deliberately scoped to survive a *reinstall on the same device*,
  /// never designed to identify the same person *across* devices), the
  /// CloudKit user record id is genuinely the same value on every device
  /// signed into one iCloud account -- the exact property already relied
  /// on for Multi-Device Sync's own shared private-database zone. Returns
  /// `nil` on any failure (no iCloud account, restricted, offline) --
  /// callers fall back to today's per-device scheme, never block or
  /// crash on this being unavailable.
  private func fetchStableAccountId(result: @escaping FlutterResult) {
    container.fetchUserRecordID { recordID, _ in
      DispatchQueue.main.async {
        result(recordID?.recordName)
      }
    }
  }

  // MARK: - Zone management

  /// A description of a CloudKit error that names the **actual** reason.
  ///
  /// `localizedDescription` on a `CKError.partialFailure` reads "Failed to
  /// modify some record zones" — true, and useless. The reason each item
  /// failed lives in `partialErrorsByItemID`, and dropping it is what turned a
  /// real user-facing sync failure into an unanswerable log line: a deleted
  /// zone, a signed-out account, and a full iCloud all print that same
  /// sentence, and they need three different fixes.
  ///
  /// Emits the numeric `CKError` code alongside the text, because the codes are
  /// stable and greppable where localized strings are neither — a log exported
  /// from a non-English device would otherwise be unreadable to us.
  ///
  /// Never includes record names, zone contents, or anything a user typed: this
  /// string reaches an exportable diagnostic log.
  /// How long CloudKit told us to wait, when it told us.
  ///
  /// A rate-limited or service-unavailable reply carries `CKErrorRetryAfterKey`
  /// — the server naming the moment it will accept traffic again. Ignoring it
  /// is not merely impolite: every request made against a throttle can extend
  /// it, so a client that keeps knocking is the reason a short penalty becomes
  /// a long one. Surfaced structurally rather than left in the message so the
  /// Dart side never has to parse an English sentence to obey it.
  ///
  /// Also present on a `partialFailure`, where the useful value hides on the
  /// per-item error rather than the outer one.
  private static func retryAfterSeconds(_ error: Error) -> Double? {
    let nsError = error as NSError
    if let seconds = nsError.userInfo[CKErrorRetryAfterKey] as? Double {
      return seconds
    }
    guard let partials = (error as? CKError)?.partialErrorsByItemID else {
      return nil
    }
    return partials.values
      .compactMap { ($0 as NSError).userInfo[CKErrorRetryAfterKey] as? Double }
      .max()
  }

  private static func describe(_ error: Error) -> String {
    guard let ckError = error as? CKError else {
      return error.localizedDescription
    }
    let head = "\(ckError.localizedDescription) [CKError \(ckError.errorCode)]"
    guard let partials = ckError.partialErrorsByItemID, !partials.isEmpty else {
      return head
    }
    // Sorted so the same failure produces the same line every time; ids are
    // zone names here, which are ours (not user content).
    let details = partials
      .map { key, value -> String in
        let code = (value as? CKError).map { "CKError \($0.errorCode)" } ?? "unknown"
        return "\(key): \(value.localizedDescription) [\(code)]"
      }
      .sorted()
      .joined(separator: "; ")
    return "\(head) — \(details)"
  }

  private func zoneID(for zoneName: String) -> CKRecordZone.ID {
    CKRecordZone.ID(zoneName: zoneName, ownerName: sharedOwnerName ?? CKCurrentUserDefaultName)
  }

  /// The user's own zone, whatever the current target.
  private func ownZoneID(for zoneName: String) -> CKRecordZone.ID {
    CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)
  }

  /// Idempotent — a zone that already exists is a cheap, harmless
  /// no-op save, per `CKModifyRecordZonesOperation`'s own documented
  /// contract. Every one of the three real operations below calls this
  /// first; none of them assume the zone already exists.
  private func ensureZoneExists(zoneName: String, completion: @escaping (Error?) -> Void) {
    // A shared zone is the owner's: a member cannot create it, and if it is
    // gone the fetch says so (`shareGone`).
    if sharedOwnerName != nil {
      completion(nil)
      return
    }
    if ensuredZoneNames.contains(zoneName) {
      completion(nil)
      return
    }
    let zone = CKRecordZone(zoneID: zoneID(for: zoneName))
    let operation = CKModifyRecordZonesOperation(recordZonesToSave: [zone], recordZoneIDsToDelete: nil)
    operation.modifyRecordZonesCompletionBlock = { [weak self] _, _, error in
      if error == nil {
        self?.ensuredZoneNames.insert(zoneName)
      }
      completion(error)
    }
    database.add(operation)
  }

  // MARK: - Save

  private func saveRecords(
    zoneName: String,
    records: [[String: Any?]],
    result: @escaping FlutterResult
  ) {
    ensureZoneExists(zoneName: zoneName) { [weak self] zoneError in
      guard let self = self else { return }
      if let zoneError = zoneError {
        // The whole batch shares one fate here -- the zone itself
        // couldn't be confirmed, so no individual record's own outcome
        // would mean anything.
        result(records.map { record in
          [
            "recordName": record["recordName"] as? String ?? "",
            "outcome": "failed",
            "message": Self.describe(zoneError),
          ]
        })
        return
      }

      let zoneID = self.zoneID(for: zoneName)
      var ckRecords: [CKRecord] = []
      var recordNameByCKRecordID: [CKRecord.ID: String] = [:]

      for entry in records {
        guard
          let recordName = entry["recordName"] as? String,
          let recordType = entry["recordType"] as? String,
          let fields = entry["fields"] as? [String: Any?]
        else { continue }
        let changeTagString = entry["changeTag"] as? String

        let ckRecord: CKRecord
        if let changeTagString = changeTagString,
          let data = Data(base64Encoded: changeTagString),
          let existing = Self.record(fromSystemFieldsData: data),
          existing.recordID.zoneID == zoneID
        {
          // An update -- reconstructs the exact CKRecord identity/state
          // this app last observed, so CKModifyRecordsOperation's own
          // default ifServerRecordUnchanged save policy can correctly
          // detect a real conflict if the server's own copy has since
          // changed.
          ckRecord = existing
        } else {
          // A genuine create, OR a changeTag whose own baked-in zone
          // doesn't match `zoneName` (real-device QA found this: an
          // entity synced under an earlier zone-naming scheme --
          // `syncZoneName()` originally derived one zone per Profile,
          // later consolidated to one fixed zone per account -- still
          // carried a changeTag whose archived CKRecord identity pointed
          // at the *old* zone). `CKRecord.recordID` is immutable once a
          // record object exists, so a zone-mismatched changeTag can
          // never be reused in place; reconstructing it and saving
          // anyway would silently re-save into the stale old zone while
          // reporting success, exactly the bug this guard closes --
          // CloudKit itself never errors on that, so nothing downstream
          // would have caught it. The only correct move for a zone
          // mismatch is a fresh create in the zone we're actually
          // targeting now -- never a real conflict risk either way: a
          // genuinely new recordName has never been saved before, and a
          // zone-mismatched one has never actually existed in *this*
          // zone before.
          let recordID = CKRecord.ID(recordName: recordName, zoneID: zoneID)
          ckRecord = CKRecord(recordType: recordType, recordID: recordID)
        }
        Self.applyFields(fields, to: ckRecord)
        ckRecords.append(ckRecord)
        recordNameByCKRecordID[ckRecord.recordID] = recordName
      }

      var outcomes: [String: [String: Any?]] = [:]
      let operation = CKModifyRecordsOperation(recordsToSave: ckRecords, recordIDsToDelete: nil)
      // Default (.ifServerRecordUnchanged) -- deliberately not overridden.
      // This is the one line that actually makes conflict detection real
      // rather than a silent last-write-wins.

      // Save records INDEPENDENTLY. In a custom zone CloudKit defaults to an
      // atomic batch, so one unsaveable record fails every other record with
      // "Atomic failure" -- and that is not theoretical: a real 1.0.0+72 build
      // produced 354 "Atomic failure" entries caused by exactly two records,
      // both "Cannot create new type PractitionerConnection in production
      // schema". A record type present in the Development environment but not
      // yet deployed to Production took every Observation, Investigation,
      // Favorite and Stack down with it, and the only symptom the user got was
      // their data quietly never reaching their other device.
      //
      // Nothing here needs all-or-nothing. Every record is its own queued job
      // with its own retry, there is no cross-record invariant, and
      // `perRecordCompletionBlock` below already distinguishes success,
      // conflict and failure per record -- atomicity was suppressing outcomes
      // this code was already prepared to handle. With it off, one bad record
      // is one failed job.
      operation.isAtomic = false
      operation.perRecordCompletionBlock = { record, error in
        let recordName = recordNameByCKRecordID[record.recordID] ?? record.recordID.recordName
        if error == nil {
          outcomes[recordName] = [
            "recordName": recordName,
            "outcome": "succeeded",
            "record": Self.encodeRecord(record, recordName: recordName),
          ]
        } else if let ckError = error as? CKError, ckError.code == .serverRecordChanged,
          let serverRecord = ckError.serverRecord
        {
          outcomes[recordName] = [
            "recordName": recordName,
            "outcome": "conflicted",
            "serverRecord": Self.encodeRecord(serverRecord, recordName: recordName),
          ]
        } else {
          outcomes[recordName] = [
            "recordName": recordName,
            "outcome": "failed",
            "message": error?.localizedDescription ?? "Unknown failure",
          ]
        }
      }
      operation.modifyRecordsCompletionBlock = { _, _, operationError in
        DispatchQueue.main.async {
          // Preserves the caller's own original ordering -- perRecordCompletionBlock
          // fires in an unspecified order, but the Dart side matches
          // outcomes back to records by recordName, not by array
          // position, so this reordering is safe either way.
          //
          // **Every record gets an outcome, always.** Non-atomic saves mean a
          // record can end up never attempted (the operation failed outright,
          // or was cancelled), and `perRecordCompletionBlock` never fires for
          // it. Dropping those silently would hand the queue back fewer
          // outcomes than it sent records, leaving those jobs unresolved with
          // nothing to retry against. A record with no reported outcome is a
          // failure, and says so.
          result(records.compactMap { entry -> [String: Any?]? in
            guard let recordName = entry["recordName"] as? String else { return nil }
            return outcomes[recordName]
              ?? [
                "recordName": recordName,
                "outcome": "failed",
                "message": operationError?.localizedDescription
                  ?? "No outcome reported for this record",
              ]
          })
        }
      }
      self.database.add(operation)
    }
  }

  // MARK: - Delete

  private func deleteRecords(
    zoneName: String,
    recordNames: [String],
    result: @escaping FlutterResult
  ) {
    let zoneID = self.zoneID(for: zoneName)
    let recordIDs = recordNames.map { CKRecord.ID(recordName: $0, zoneID: zoneID) }
    var outcomes: [String: [String: Any?]] = [:]

    let operation = CKModifyRecordsOperation(recordsToSave: nil, recordIDsToDelete: recordIDs)
    operation.perRecordCompletionBlock = { record, error in
      // Deliberately unused for the delete path -- CKModifyRecordsOperation's
      // perRecordCompletionBlock only ever fires for recordsToSave, never
      // recordIDsToDelete (confirmed via Apple's own documentation) --
      // this delete path relies on modifyRecordsCompletionBlock's own
      // deletedRecordIDs list instead, below.
      _ = record
      _ = error
    }
    operation.modifyRecordsCompletionBlock = { _, deletedRecordIDs, error in
      let deletedNames = Set((deletedRecordIDs ?? []).map { $0.recordName })
      for recordName in recordNames {
        if deletedNames.contains(recordName) {
          outcomes[recordName] = ["recordName": recordName, "outcome": "succeeded"]
        } else if let ckError = error as? CKError, ckError.code == .partialFailure,
          let partialErrors = ckError.partialErrorsByItemID,
          let itemError = partialErrors[CKRecord.ID(recordName: recordName, zoneID: zoneID)]
        {
          // CloudKit treats deleting an already-absent record as a
          // genuine per-item error (unknownItem), not silent success --
          // this transport's own contract (SyncDeleteOutcome's Dart doc)
          // treats that specific case as success anyway, since the
          // caller's desired end state ("this record no longer exists")
          // is already true.
          if let ckItemError = itemError as? CKError, ckItemError.code == .unknownItem {
            outcomes[recordName] = ["recordName": recordName, "outcome": "succeeded"]
          } else {
            outcomes[recordName] = [
              "recordName": recordName, "outcome": "failed",
              "message": itemError.localizedDescription,
            ]
          }
        } else {
          outcomes[recordName] = [
            "recordName": recordName, "outcome": "failed",
            "message": error?.localizedDescription ?? "Unknown failure",
          ]
        }
      }
      DispatchQueue.main.async {
        result(recordNames.compactMap { outcomes[$0] })
      }
    }
    database.add(operation)
  }

  // MARK: - Fetch changes

  private func fetchChanges(
    zoneName: String,
    changeToken: String?,
    result: @escaping FlutterResult
  ) {
    ensureZoneExists(zoneName: zoneName) { [weak self] zoneError in
      guard let self = self else { return }
      if let zoneError = zoneError {
        // Real-device QA: this branch resolved with a fake empty success
        // too, before the same fix was applied to the completion blocks
        // below -- a genuine zone-confirmation failure (account/network/
        // permission) would have looked identical to "connected, and
        // genuinely nothing changed," exactly the same silent-failure
        // shape as everything else fixed in this pass.
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "fetchChangesFailed",
              message: Self.describe(zoneError),
              details: Self.retryAfterSeconds(zoneError).map {
                ["retryAfterSeconds": $0]
              }
            )
          )
        }
        return
      }

      let zoneID = self.zoneID(for: zoneName)
      let previousToken: CKServerChangeToken? = changeToken.flatMap { Self.changeToken(fromBase64: $0) }

      let config = CKFetchRecordZoneChangesOperation.ZoneConfiguration()
      config.previousServerChangeToken = previousToken
      let operation = CKFetchRecordZoneChangesOperation(
        recordZoneIDs: [zoneID],
        configurationsByRecordZoneID: [zoneID: config]
      )

      var changedRecords: [[String: Any?]] = []
      var deletedRecordNames: [String] = []
      var newChangeToken: CKServerChangeToken?
      var moreComing = false
      // Real-device QA: both completion blocks below used to discard
      // their own error parameter entirely (`_`) -- a genuine CloudKit
      // fetch failure (an expired/invalid change token is the concrete
      // case found; a network error or revoked zone access are the same
      // class) still resolved this whole call as if it had succeeded
      // with zero changes, identical in shape to a real "nothing new"
      // pull. The Dart side's own `fetchChanges` has no way to tell a
      // genuine failure apart from that unless this channel actually
      // reports one.
      var fetchError: Error?

      operation.recordChangedBlock = { record in
        changedRecords.append(Self.encodeRecord(record, recordName: record.recordID.recordName))
      }
      operation.recordWithIDWasDeletedBlock = { recordID, _ in
        deletedRecordNames.append(recordID.recordName)
      }
      operation.recordZoneChangeTokensUpdatedBlock = { _, token, _ in
        // A checkpoint mid-fetch (a large zone) -- keep the freshest
        // token seen so far in case the operation is interrupted before
        // its own final completion block fires.
        if let token = token {
          newChangeToken = token
        }
      }
      operation.recordZoneFetchCompletionBlock = { _, token, _, more, error in
        if let token = token {
          newChangeToken = token
        }
        moreComing = more
        if let error = error {
          fetchError = error
        }
      }
      operation.fetchRecordZoneChangesCompletionBlock = { error in
        if let error = error {
          fetchError = error
        }
        DispatchQueue.main.async {
          if let fetchError = fetchError {
            // The owner stopped sharing or removed this user: the shared
            // zone is gone for them. Named apart from every other failure,
            // because it is the only one after which Aurum switches this
            // device back to the user's own inventory.
            let gone = self.sharedOwnerName != nil && Self.isShareGone(fetchError)
            result(
              FlutterError(
                code: gone ? "shareGone" : "fetchChangesFailed",
                message: Self.describe(fetchError),
                details: Self.retryAfterSeconds(fetchError).map {
                  ["retryAfterSeconds": $0]
                }
              )
            )
            return
          }
          result([
            "changedRecords": changedRecords,
            "deletedRecordNames": deletedRecordNames,
            "changeToken": newChangeToken.flatMap { Self.base64(for: $0) } as Any?,
            "hasMore": moreComing,
          ])
        }
      }
      self.database.add(operation)
    }
  }

  // MARK: - Sharing

  /// True when [error] says the shared zone is no longer reachable by this
  /// user: deleted, unshared, or their access removed.
  private static func isShareGone(_ error: Error) -> Bool {
    guard let ckError = error as? CKError else { return false }
    let goneCodes: Set<CKError.Code> = [.zoneNotFound, .userDeletedZone, .unknownItem]
    if goneCodes.contains(ckError.code) { return true }
    if let partials = ckError.partialErrorsByItemID, !partials.isEmpty {
      return partials.values.allSatisfy { ($0 as? CKError).map { goneCodes.contains($0.code) } ?? false }
    }
    return false
  }

  private static func permissionString(_ permission: CKShare.ParticipantPermission) -> String {
    switch permission {
    case .readWrite: return "readWrite"
    case .readOnly: return "readOnly"
    default: return "none"
    }
  }

  private static func ownerDisplayName(_ share: CKShare) -> String? {
    guard let components = share.owner.userIdentity.nameComponents else { return nil }
    let name = PersonNameComponentsFormatter.localizedString(from: components, style: .default)
    return name.isEmpty ? nil : name
  }

  private func zoneWideShareID(in zoneID: CKRecordZone.ID) -> CKRecord.ID {
    CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
  }

  /// For a member: their permission and the owner's name, or `shareGone`.
  /// For the owner: whether the inventory is shared, and with how many.
  private func shareStatus(zoneName: String, result: @escaping FlutterResult) {
    let member = sharedOwnerName != nil
    let shareID = zoneWideShareID(in: member ? zoneID(for: zoneName) : ownZoneID(for: zoneName))
    let db = member ? container.sharedCloudDatabase : container.privateCloudDatabase
    db.fetch(withRecordID: shareID) { record, error in
      DispatchQueue.main.async {
        if let error = error {
          if !member, (error as? CKError)?.code == .unknownItem
            || (error as? CKError)?.code == .zoneNotFound
          {
            result(["role": "owner", "people": 0])
          } else if member, Self.isShareGone(error) {
            result(FlutterError(code: "shareGone", message: Self.describe(error), details: nil))
          } else {
            result(FlutterError(code: "shareStatusFailed", message: Self.describe(error), details: nil))
          }
          return
        }
        guard let share = record as? CKShare else {
          result(["role": member ? "member" : "owner", "people": 0])
          return
        }
        if member {
          result([
            "role": "member",
            "permission": Self.permissionString(share.currentUserParticipant?.permission ?? .unknown),
            "ownerName": Self.ownerDisplayName(share),
          ])
        } else {
          let people = share.participants.filter { $0.role != .owner }.count
          result(["role": "owner", "people": people])
        }
      }
    }
  }

  /// Shows Apple's sharing screen for the user's own inventory, creating
  /// the share first if there is none. Invitations, permissions (Can make
  /// changes / View only), removing people and Stop Sharing all happen on
  /// that screen. Dart hears `shareChanged` after a change there.
  private func presentShare(zoneName: String, title: String, result: @escaping FlutterResult) {
    // Only the user's own inventory is shared from here; Dart never offers
    // it to a member.
    guard sharedOwnerName == nil else {
      result(FlutterError(code: "shareFailed", message: "A member cannot share", details: nil))
      return
    }
    // The zone must exist before it can be shared: a new user may not have
    // synced yet.
    ensureZoneExists(zoneName: zoneName) { [weak self] zoneError in
      guard let self = self else { return }
      if let zoneError = zoneError {
        DispatchQueue.main.async {
          result(FlutterError(code: "shareFailed", message: Self.describe(zoneError), details: nil))
        }
        return
      }
      self.fetchOrCreateShare(zoneName: zoneName, title: title, result: result)
    }
  }

  private func fetchOrCreateShare(zoneName: String, title: String, result: @escaping FlutterResult) {
    let zoneID = ownZoneID(for: zoneName)
    let db = container.privateCloudDatabase
    db.fetch(withRecordID: zoneWideShareID(in: zoneID)) { [weak self] record, error in
      guard let self = self else { return }
      if let share = record as? CKShare {
        DispatchQueue.main.async { self.showSharingController(share: share, result: result) }
        return
      }
      if let error = error, (error as? CKError)?.code != .unknownItem {
        DispatchQueue.main.async {
          result(FlutterError(code: "shareFailed", message: Self.describe(error), details: nil))
        }
        return
      }
      let share = CKShare(recordZoneID: zoneID)
      share[CKShare.SystemFieldKey.title] = title as CKRecordValue
      // Nobody gets in by the link alone: only people the owner invites.
      share.publicPermission = .none
      let operation = CKModifyRecordsOperation(recordsToSave: [share], recordIDsToDelete: nil)
      operation.modifyRecordsCompletionBlock = { saved, _, saveError in
        DispatchQueue.main.async {
          if let saveError = saveError {
            result(FlutterError(code: "shareFailed", message: Self.describe(saveError), details: nil))
            return
          }
          let savedShare = (saved?.first as? CKShare) ?? share
          self.showSharingController(share: savedShare, result: result)
        }
      }
      db.add(operation)
    }
  }

  private func showSharingController(share: CKShare, result: @escaping FlutterResult) {
    guard let presenter = Self.topViewController() else {
      result(FlutterError(code: "shareFailed", message: "Nothing to present on", details: nil))
      return
    }
    let controller = UICloudSharingController(share: share, container: container)
    controller.availablePermissions = [.allowPrivate, .allowReadWrite, .allowReadOnly]
    controller.delegate = self
    // iPad shows it as a popover, which needs an anchor.
    if let popover = controller.popoverPresentationController {
      popover.sourceView = presenter.view
      popover.sourceRect = CGRect(
        x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 0, height: 0)
      popover.permittedArrowDirections = []
    }
    sharingController = controller
    presenter.present(controller, animated: true)
    result(nil)
  }

  private static func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow }
    var top = window?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }

  /// A member leaves: deleting the shared zone from their shared database
  /// removes them from the share. The owner's data is untouched.
  private func leaveShare(zoneName: String, result: @escaping FlutterResult) {
    guard let owner = sharedOwnerName else {
      result(nil)
      return
    }
    let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: owner)
    let operation = CKModifyRecordZonesOperation(recordZonesToSave: nil, recordZoneIDsToDelete: [zoneID])
    operation.modifyRecordZonesCompletionBlock = { _, _, error in
      DispatchQueue.main.async {
        // Already gone counts as left.
        if let error = error, !Self.isShareGone(error) {
          result(FlutterError(code: "leaveFailed", message: Self.describe(error), details: nil))
        } else {
          result(nil)
        }
      }
    }
    container.sharedCloudDatabase.add(operation)
  }

  /// Accepts an invitation the user tapped (see SceneDelegate), then tells
  /// Dart, which asks whether to join.
  func acceptShare(_ metadata: CKShare.Metadata) {
    let operation = CKAcceptSharesOperation(shareMetadatas: [metadata])
    operation.perShareResultBlock = { [weak self] acceptedMetadata, shareResult in
      DispatchQueue.main.async {
        guard let self = self else { return }
        let zoneID = acceptedMetadata.share.recordID.zoneID
        switch shareResult {
        case .success(let share):
          self.acceptedShare = [
            "zoneName": zoneID.zoneName,
            "ownerName": zoneID.ownerName,
            "permission": Self.permissionString(acceptedMetadata.participantPermission),
            "ownerDisplayName": Self.ownerDisplayName(share),
          ]
        case .failure(let error):
          self.acceptedShare = [
            "error": Self.describe(error)
          ]
        }
        self.channel?.invokeMethod("shareAccepted", arguments: nil)
      }
    }
    // The invitation can come from another container only by mistake;
    // accepting it there would never reach Aurum's data.
    guard metadata.containerIdentifier == Self.containerIdentifier else { return }
    container.add(operation)
  }

  // MARK: - Record <-> wire-format encoding

  /// The one opaque text field every synchronized `CKRecord` carries —
  /// `export_entity_codecs.dart`'s already-encoded JSON for whichever
  /// domain entity this record represents (`sync_entity_codec.dart`'s
  /// own doc: "CloudKit itself never inspects these keys, only this
  /// app's own decode step does").
  private static let payloadFieldKey = "payloadJSON"

  private static func applyFields(_ fields: [String: Any?], to record: CKRecord) {
    guard let data = try? JSONSerialization.data(withJSONObject: fields.compactMapValues { $0 }),
      let json = String(data: data, encoding: .utf8)
    else { return }
    record[payloadFieldKey] = json as CKRecordValue
  }

  private static func decodedFields(from record: CKRecord) -> [String: Any?] {
    guard let json = record[payloadFieldKey] as? String,
      let data = json.data(using: .utf8),
      let decoded = try? JSONSerialization.jsonObject(with: data) as? [String: Any?]
    else { return [:] }
    return decoded
  }

  private static func encodeRecord(_ record: CKRecord, recordName: String) -> [String: Any?] {
    [
      "recordName": recordName,
      "recordType": record.recordType,
      "fields": decodedFields(from: record),
      "changeTag": systemFieldsData(for: record).flatMap { $0.base64EncodedString() },
    ]
  }

  // MARK: - CKRecord identity round-trip (see this file's own top-level doc)

  private static func systemFieldsData(for record: CKRecord) -> Data? {
    let archiver = NSKeyedArchiver(requiringSecureCoding: true)
    record.encodeSystemFields(with: archiver)
    archiver.finishEncoding()
    return archiver.encodedData
  }

  private static func record(fromSystemFieldsData data: Data) -> CKRecord? {
    guard let unarchiver = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
    unarchiver.requiresSecureCoding = true
    return CKRecord(coder: unarchiver)
  }

  // MARK: - CKServerChangeToken round-trip

  private static func base64(for token: CKServerChangeToken) -> String? {
    guard let data = try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true)
    else { return nil }
    return data.base64EncodedString()
  }

  private static func changeToken(fromBase64 base64: String) -> CKServerChangeToken? {
    guard let data = Data(base64Encoded: base64) else { return nil }
    return try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: data)
  }
}

extension CloudKitChannel: UICloudSharingControllerDelegate {
  func itemTitle(for csc: UICloudSharingController) -> String? {
    "Aurum inventory"
  }

  func cloudSharingController(
    _ csc: UICloudSharingController, failedToSaveShareWithError error: Error
  ) {
    channel?.invokeMethod("shareChanged", arguments: nil)
  }

  func cloudSharingControllerDidSaveShare(_ csc: UICloudSharingController) {
    channel?.invokeMethod("shareChanged", arguments: nil)
  }

  func cloudSharingControllerDidStopSharing(_ csc: UICloudSharingController) {
    channel?.invokeMethod("shareChanged", arguments: nil)
  }
}

extension CloudKitChannel: FlutterSceneLifeCycleDelegate {
  /// Aurum opened from a sharing invitation: accept it. Returns false so
  /// Flutter and other plugins still handle the connection as usual.
  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    if let metadata = connectionOptions?.cloudKitShareMetadata {
      acceptShare(metadata)
    }
    return false
  }
}

