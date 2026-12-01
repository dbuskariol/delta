import AppKit
import DeltaCore
import Foundation
import UniformTypeIdentifiers

private enum KeychainSecretSnapshot: Sendable {
    case missing
    case value(String)

    static func capture(
        account: String,
        secretStore: KeychainSecretStore
    ) throws -> KeychainSecretSnapshot {
        do {
            return .value(
                try secretStore.load(
                    account: account,
                    authenticationPolicy: .allowUserInteraction
                )
            )
        } catch KeychainSecretError.itemNotFound {
            return .missing
        }
    }

    func restore(account: String, secretStore: KeychainSecretStore) throws {
        switch self {
        case .missing:
            try secretStore.delete(
                account: account,
                authenticationPolicy: .allowUserInteraction
            )
        case let .value(secret):
            try secretStore.save(
                secret: secret,
                account: account,
                authenticationPolicy: .allowUserInteraction
            )
        }
    }
}


extension DeltaAppModel {
    @discardableResult
    func createRepository(
        name: String,
        backend: RepositoryBackend,
        format: BackupFormat = .delta,
        timeMachineSettings: TimeMachineRepositorySettings? = nil,
        storageMode: SecretStorageMode = .appManagedKeychain,
        passphrase: String? = nil,
        backendCredentials: [String: String] = [:]
    ) -> Bool {
        guard let database = requirePersistentDatabase() else { return false }
        var rollbackSecretAccounts = Set<String>()
        var persistedRepositoryID: UUID?
        let userManagedPassphrase = passphrase ?? ""
        do {
            let validated = try repositoryValidator.validate(
                name: name,
                backend: backend,
                format: format,
                timeMachineSettings: timeMachineSettings
            )
            let repositoryID = UUID()
            let localState = format == .delta
                ? localRepositoryStateInspector.state(for: validated.backend)
                : nil
            let reconnectsPreparedLocalDestination = localState?.isPrepared == true
            if storageMode == .userManagedPassphrase {
                guard
                    !userManagedPassphrase.isEmpty,
                    format != .timeMachine
                        || userManagedPassphrase.utf8.count
                            <= TimeMachineRepositorySettings.maximumDiskPasswordBytes
                else {
                    throw DeltaUIError.message(
                        format == .timeMachine
                            ? "Enter a Time Machine encryption password no larger than 4 KiB."
                            : "An encryption passphrase is required for user-managed destinations."
                    )
                }
            } else if reconnectsPreparedLocalDestination {
                throw DeltaUIError.message(existingLocalDestinationRequiresPasswordMessage(path: localState?.path))
            }
            let credentialReferences = try credentialResolver.saveCredentials(backendCredentials, repositoryID: repositoryID)
            rollbackSecretAccounts.formUnion(credentialReferences.map(\.keychainAccount))
            let repository = BackupRepository(
                id: repositoryID,
                name: validated.name,
                backend: validated.backend,
                format: validated.format,
                timeMachineSettings: validated.timeMachineSettings,
                secretStorageMode: storageMode,
                credentialReferences: credentialReferences
            )
            switch storageMode {
            case .appManagedKeychain:
                _ = try secretStore.generateAndSave(account: repository.keychainAccount)
                rollbackSecretAccounts.insert(repository.keychainAccount)
            case .userManagedPassphrase:
                try secretStore.save(secret: userManagedPassphrase, account: repository.keychainAccount)
                rollbackSecretAccounts.insert(repository.keychainAccount)
            }
            if let manifestAccount = repository.timeMachineSettings?.manifestKeychainAccount {
                _ = try secretStore.generateAndSave(account: manifestAccount)
                rollbackSecretAccounts.insert(manifestAccount)
            }
            try database.saveRepository(repository)
            if let settings = repository.timeMachineSettings {
                try database.saveTimeMachineDestinationState(
                    TimeMachineDestinationState(
                        repositoryID: repository.id,
                        storeID: settings.storeID
                    )
                )
            }
            persistedRepositoryID = repository.id
            if reconnectsPreparedLocalDestination {
                try validateExistingDestination(repository, database: database, path: localState?.path)
                try? database.appendEvent(EventLog(level: .info, message: "Destination '\(repository.name)' was connected to existing encrypted backup data."))
            } else {
                try? database.appendEvent(EventLog(level: .info, message: "Destination '\(repository.name)' was created."))
            }
            reload()
            if repository.format == .timeMachine {
                notifyTimeMachineServiceToReload()
            }
            if !reconnectsPreparedLocalDestination {
                initializeRepository(repository)
            }
            return true
        } catch {
            if let persistedRepositoryID {
                try? database.deleteRepository(id: persistedRepositoryID)
            }
            rollbackSecrets(accounts: rollbackSecretAccounts)
            alertMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func reconnectTimeMachineRepository(
        name: String,
        backend: RepositoryBackend,
        cacheLimitBytes: Int64,
        recoveryPassword: String,
        backendCredentials: [String: String] = [:]
    ) async -> Bool {
        guard let database = requirePersistentDatabase() else { return false }
        guard !localOperationIsRunning else {
            alertMessage = "Wait for the current Delta job to finish, then reconnect this Time Machine disk."
            return false
        }
        localOperationIsRunning = true
        isWorking = true
        activeOperation = ActiveOperation(
            kind: .check,
            title: "Reconnecting \(name)",
            detail: "Authenticating the remote Time Machine disk"
        )
        defer {
            localOperationIsRunning = false
            isWorking = false
            activeOperation = nil
        }

        let secretStore = self.secretStore
        let credentialResolver = self.credentialResolver
        let rcloneExecutableURL = RcloneExecutableLocator().locate()
        let suppliedPassword = recoveryPassword
        let result = await Task.detached(priority: .userInitiated) {
            () -> Result<BackupRepository, Error> in
            let repositoryID = UUID()
            var credentialReferences: [RepositoryCredentialReference] = []
            var persistedRepository = false
            var passwordSnapshot: KeychainSecretSnapshot?
            var manifestSnapshot: KeychainSecretSnapshot?
            var passwordWasWritten = false
            var manifestWasWritten = false
            var recoveredRepository: BackupRepository?
            do {
                let placeholderSettings = TimeMachineRepositorySettings(
                    volumeName: "Discovering Time Machine Disk",
                    imageCapacityBytes: TimeMachineRepositorySettings.defaultImageCapacityBytes,
                    cacheLimitBytes: cacheLimitBytes
                )
                let validated = try BackupRepositoryValidator().validate(
                    name: name,
                    backend: backend,
                    format: .timeMachine,
                    timeMachineSettings: placeholderSettings
                )
                credentialReferences = try credentialResolver.saveCredentials(
                    backendCredentials,
                    repositoryID: repositoryID
                )
                let provisional = BackupRepository(
                    id: repositoryID,
                    name: validated.name,
                    backend: validated.backend,
                    format: .timeMachine,
                    timeMachineSettings: placeholderSettings,
                    credentialReferences: credentialReferences
                )
                let inspector = TimeMachineDestinationRecoveryInspector(
                    transportFactory: TimeMachineObjectTransportFactory(
                        credentialResolver: credentialResolver,
                        rcloneExecutableURL: rcloneExecutableURL
                    )
                )
                let bootstrap = try inspector.discoverBootstrap(for: provisional)
                let discoveredSettings = try bootstrap.recoveredSettings(
                    cacheLimitBytes: cacheLimitBytes
                )
                let password: String
                if suppliedPassword.isEmpty {
                    do {
                        password = try secretStore.load(
                            account: discoveredSettings.diskPasswordKeychainAccount,
                            authenticationPolicy: .allowUserInteraction
                        )
                    } catch KeychainSecretError.itemNotFound {
                        throw DeltaUIError.message(
                            "No recovery key for this disk is saved on this Mac. Enter its original encryption password or exported recovery key."
                        )
                    }
                } else {
                    password = suppliedPassword
                }
                let recovery = try inspector.recover(
                    provisional,
                    password: password,
                    cacheLimitBytes: cacheLimitBytes
                )
                if try database.fetchRepositories().contains(where: {
                    $0.timeMachineSettings?.storeID == recovery.settings.storeID
                }) {
                    throw DeltaUIError.message(
                        "This Time Machine disk is already connected to Delta."
                    )
                }

                let storageMode: SecretStorageMode = suppliedPassword.isEmpty
                    ? .appManagedKeychain
                    : .userManagedPassphrase
                let repository = BackupRepository(
                    id: repositoryID,
                    name: validated.name,
                    backend: validated.backend,
                    format: .timeMachine,
                    timeMachineSettings: recovery.settings,
                    secretStorageMode: storageMode,
                    credentialReferences: credentialReferences,
                    lastVerifiedAt: Date()
                )
                recoveredRepository = repository

                if !suppliedPassword.isEmpty {
                    passwordSnapshot = try KeychainSecretSnapshot.capture(
                        account: repository.keychainAccount,
                        secretStore: secretStore
                    )
                    try secretStore.save(
                        secret: password,
                        account: repository.keychainAccount,
                        authenticationPolicy: .allowUserInteraction
                    )
                    passwordWasWritten = true
                }
                guard let settings = repository.timeMachineSettings else {
                    throw TimeMachineDestinationManagerError.missingSettings
                }
                manifestSnapshot = try KeychainSecretSnapshot.capture(
                    account: settings.manifestKeychainAccount,
                    secretStore: secretStore
                )
                try secretStore.save(
                    secret: recovery.manifestKey.base64EncodedString(),
                    account: settings.manifestKeychainAccount,
                    authenticationPolicy: .allowUserInteraction
                )
                manifestWasWritten = true

                try database.saveRepository(repository)
                persistedRepository = true
                try database.saveTimeMachineDestinationState(
                    TimeMachineDestinationState(
                        repositoryID: repository.id,
                        storeID: settings.storeID,
                        lifecycle: recovery.committedGeneration == nil
                            ? .needsRepair
                            : .waitingForPermissions,
                        committedGeneration: recovery.committedGeneration ?? 0,
                        committedManifestDigest: recovery.committedManifestDigest,
                        lastError: recovery.committedGeneration == nil
                            ? "The recovery record is valid, but initial remote disk preparation did not finish. Use Repair Destination Setup before connecting."
                            : nil,
                        lastFailureContext: recovery.committedGeneration == nil
                            ? .remotePreparation
                            : nil
                    )
                )
                try? database.appendEvent(
                    EventLog(
                        level: .info,
                        message: recovery.committedGeneration == nil
                            ? "Time Machine recovery material for '\(repository.name)' was authenticated, but initial disk preparation still needs repair."
                            : "Existing Time Machine disk '\(repository.name)' was authenticated and reconnected."
                    )
                )
                return .success(repository)
            } catch {
                var rollbackFailures: [String] = []
                if persistedRepository {
                    do {
                        try database.deleteRepository(id: repositoryID)
                    } catch {
                        rollbackFailures.append("local configuration cleanup")
                    }
                }
                if manifestWasWritten,
                   let manifestSnapshot,
                   let account = recoveredRepository?.timeMachineSettings?.manifestKeychainAccount {
                    do {
                        try manifestSnapshot.restore(account: account, secretStore: secretStore)
                    } catch {
                        rollbackFailures.append("manifest-key rollback")
                    }
                }
                if passwordWasWritten,
                   let passwordSnapshot,
                   let account = recoveredRepository?.keychainAccount {
                    do {
                        try passwordSnapshot.restore(account: account, secretStore: secretStore)
                    } catch {
                        rollbackFailures.append("recovery-key rollback")
                    }
                }
                for reference in credentialReferences {
                    do {
                        try credentialResolver.deleteSecret(reference.keychainAccount)
                    } catch {
                        rollbackFailures.append("provider-credential cleanup")
                    }
                }
                if rollbackFailures.isEmpty {
                    return .failure(error)
                }
                return .failure(
                    DeltaUIError.message(
                        "\(error.localizedDescription) Delta also could not finish: \(Set(rollbackFailures).sorted().joined(separator: ", "))."
                    )
                )
            }
        }.value

        switch result {
        case .success:
            reload()
            notifyTimeMachineServiceToReload()
            return true
        case let .failure(error):
            alertMessage = SensitiveLogRedactor.redact(error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func saveRepository(
        _ repository: BackupRepository,
        name: String,
        backend: RepositoryBackend,
        timeMachineSettings: TimeMachineRepositorySettings? = nil,
        backendCredentials: [String: String] = [:]
    ) -> Bool {
        guard let database = requirePersistentDatabase() else { return false }
        var previousRepository = repository
        do {
            if repository.format == .timeMachine,
               let state = try database.fetchTimeMachineDestinationState(repositoryID: repository.id),
               state.blocksConfigurationChanges {
                throw DeltaUIError.message(
                    "Disconnect this Time Machine disk before changing its remote storage settings."
                )
            }
            let validated = try repositoryValidator.validate(
                name: name,
                backend: backend,
                format: repository.format,
                timeMachineSettings: timeMachineSettings ?? repository.timeMachineSettings,
                validateLocalAvailability: backend != repository.backend
            )
            var updatedRepository = repository
            updatedRepository.name = validated.name
            updatedRepository.backend = validated.backend
            updatedRepository.timeMachineSettings = validated.timeMachineSettings
            if repository.format == .timeMachine,
               let original = repository.timeMachineSettings,
               let updated = updatedRepository.timeMachineSettings,
               (updated.storeID != original.storeID
                    || updated.volumeName != original.volumeName
                    || updated.imageCapacityBytes != original.imageCapacityBytes
                    || updated.manifestKeychainAccount != original.manifestKeychainAccount) {
                throw DeltaUIError.message(
                    "A Time Machine disk's identity, name, and logical capacity cannot change after creation. You can still change its cache limit or remote connection settings."
                )
            }
            let localState = repository.format == .delta
                ? localRepositoryStateInspector.state(for: validated.backend)
                : nil
            let reconnectsPreparedLocalDestination = localState?.isPrepared == true
            if reconnectsPreparedLocalDestination, updatedRepository.backend != repository.backend {
                throw DeltaUIError.message(existingLocalDestinationRequiresPasswordMessage(path: localState?.path))
            }
            try credentialResolver.withUpdatedCredentials(
                backendCredentials,
                existingReferences: repository.credentialReferences,
                repositoryID: repository.id,
                allowedKeys: ResticBackendCredentialTemplates.keys(for: backend.kind)
            ) { credentialReferences in
                updatedRepository.credentialReferences = credentialReferences
                if updatedRepository.backend != repository.backend
                    || updatedRepository.credentialReferences != repository.credentialReferences {
                    updatedRepository.lastVerifiedAt = nil
                }
                previousRepository = repository
                try database.saveRepository(updatedRepository)
                if reconnectsPreparedLocalDestination && updatedRepository.lastVerifiedAt == nil {
                    try validateExistingDestination(
                        updatedRepository,
                        database: database,
                        path: localState?.path
                    )
                }
                try database.appendEvent(EventLog(level: .info, message: "Destination '\(updatedRepository.name)' was updated."))
            }
            reload()
            if updatedRepository.format == .timeMachine {
                notifyTimeMachineServiceToReload()
            }
            return true
        } catch {
            try? database.saveRepository(previousRepository)
            alertMessage = error.localizedDescription
            return false
        }
    }

    func reconnectRepositoryPassword(_ repository: BackupRepository, originalPassword: String) async throws -> String? {
        guard let database else {
            throw DeltaUIError.message(
                persistentStoreErrorMessage
                    ?? "Delta cannot access its local app data. Reopen Delta and try again."
            )
        }
        guard !localOperationIsRunning else {
            throw DeltaUIError.message("Wait for the current Delta job to finish, then reconnect this destination.")
        }
        localOperationIsRunning = true
        isWorking = true
        activeOperation = ActiveOperation(
            kind: .check,
            repositoryID: repository.id,
            title: "Reconnecting \(repository.name)",
            detail: "Validating the original encryption password"
        )
        defer {
            localOperationIsRunning = false
            isWorking = false
            activeOperation = nil
        }
        let manager = makeRepositoryPasswordManager()
        let result = await Task.detached(priority: .userInitiated) {
            Result { try manager.reconnect(repository: repository, originalPassword: originalPassword) }
        }.value

        switch result {
        case .success:
            var updatedRepository = repository
            updatedRepository.secretStorageMode = .userManagedPassphrase
            updatedRepository.lastVerifiedAt = Date()
            do {
                try database.saveRepository(updatedRepository)
                try database.appendEvent(EventLog(level: .info, message: "Password access for destination '\(repository.name)' was reconnected and verified."))
            } catch {
                reload()
                return "The original password was verified and saved, but Delta could not update its local status: \(error.localizedDescription)"
            }
            reload()
            return nil
        case let .failure(error):
            throw error
        }
    }

    func timeMachineRecoveryKey(for repository: BackupRepository) async throws -> String {
        guard
            repository.format == .timeMachine,
            repository.secretStorageMode == .appManagedKeychain
        else {
            throw DeltaUIError.message(
                "This destination does not use an app-managed Time Machine recovery key."
            )
        }
        let secretStore = self.secretStore
        return try await Task.detached(priority: .userInitiated) {
            try secretStore.load(
                account: repository.keychainAccount,
                authenticationPolicy: .allowUserInteraction
            )
        }.value
    }

    func rotateRepositoryPassword(_ repository: BackupRepository, newPassword: String) async throws -> String? {
        guard let database else {
            throw DeltaUIError.message(
                persistentStoreErrorMessage
                    ?? "Delta cannot access its local app data. Reopen Delta and try again."
            )
        }
        guard !localOperationIsRunning else {
            throw DeltaUIError.message("Wait for the current Delta job to finish, then change this password.")
        }
        localOperationIsRunning = true
        isWorking = true
        activeOperation = ActiveOperation(
            kind: .check,
            repositoryID: repository.id,
            title: "Changing password for \(repository.name)",
            detail: "Adding and verifying a new encryption key"
        )
        defer {
            localOperationIsRunning = false
            isWorking = false
            activeOperation = nil
        }
        let manager = makeRepositoryPasswordManager()
        let result = await Task.detached(priority: .userInitiated) {
            Result { try manager.rotate(repository: repository, newPassword: newPassword) }
        }.value

        switch result {
        case let .success(changeResult):
            var updatedRepository = repository
            updatedRepository.secretStorageMode = .userManagedPassphrase
            updatedRepository.lastVerifiedAt = Date()
            let retainedOldKey = changeResult == .completedWithOldKeyRetained
            var warnings: [String] = []
            if retainedOldKey {
                warnings.append("The new password is active and verified, but Delta could not retire the previous encryption key. Backups can continue; retry the password change after checking destination availability.")
            }
            do {
                try database.saveRepository(updatedRepository)
                try database.appendEvent(
                    EventLog(
                        level: retainedOldKey ? .warning : .info,
                        message: retainedOldKey
                            ? "The password for destination '\(repository.name)' was changed, but its previous encryption key could not be retired."
                            : "The password for destination '\(repository.name)' was changed and the previous encryption key was retired."
                    )
                )
            } catch {
                warnings.append("The password was changed and verified, but Delta could not update its local status: \(error.localizedDescription)")
            }
            reload()
            return warnings.isEmpty ? nil : warnings.joined(separator: " ")
        case let .failure(error):
            throw error
        }
    }

    private func rollbackSecrets(accounts: Set<String>) {
        for account in accounts {
            try? secretStore.delete(account: account)
        }
    }

    private func validateExistingDestination(_ repository: BackupRepository, database: DeltaDatabase, path: String?) throws {
        do {
            _ = try makeCoordinator(database: database).refreshSnapshots(repository: repository)
        } catch {
            throw DeltaUIError.message(existingLocalDestinationPasswordMismatchMessage(path: path, error: error))
        }
    }

    private func existingLocalDestinationRequiresPasswordMessage(path: String?) -> String {
        let location = path.map { " at '\($0)'" } ?? ""
        return "This destination\(location) already contains encrypted backup data. Enter the original encryption password with User-managed passphrase to reconnect it, or choose an empty folder to start fresh."
    }

    private func existingLocalDestinationPasswordMismatchMessage(path: String?, error: Error) -> String {
        let location = path.map { " at '\($0)'" } ?? ""
        let detail = error.localizedDescription
        if detail.localizedCaseInsensitiveContains("encryption password")
            || detail.localizedCaseInsensitiveContains("wrong password")
            || detail.localizedCaseInsensitiveContains("no key found") {
            return "This destination\(location) already contains encrypted backup data, but the saved password does not unlock it. Enter the original encryption password, or choose an empty folder to start fresh."
        }
        return "Delta could not connect to the existing encrypted backup data\(location): \(detail)"
    }


    func deleteRepository(_ repository: BackupRepository, forceLocalRemoval: Bool = false) {
        guard let database = requirePersistentDatabase() else { return }
        var timeMachineRemovalFingerprint: String?
        var leavesUnverifiedSystemDestination = false
        if repository.format == .timeMachine {
            let state = timeMachineStatesByRepository[repository.id]
            let removalMode = TimeMachineDestinationDeletionPolicy.mode(
                for: state,
                forceLocalRemoval: forceLocalRemoval
            )
            switch removalMode {
            case .busyTransition:
                alertMessage = "Wait for the current Time Machine disk operation to finish, then remove this destination."
                return
            case .removeVerifiedSystemAndLocal:
                if !TimeMachineInstalledApplicationPolicy.isCanonicalInstallation(bundleURL: Bundle.main.bundleURL) {
                    pendingForceRemovalDestination = ForceRemovalRequest(
                        repository: repository,
                        reason: TimeMachineInstalledApplicationPolicy.recoveryMessage
                    )
                    return
                }
                if !fullDiskAccessStatus.hasLikelyFullDiskAccess {
                    pendingForceRemovalDestination = ForceRemovalRequest(
                        repository: repository,
                        reason: "Full Disk Access is required before macOS can automatically remove this Time Machine disk."
                    )
                    return
                }
                if timeMachineServiceStatus != .enabled || timeMachineSetupHelperStatus != .enabled {
                    pendingForceRemovalDestination = ForceRemovalRequest(
                        repository: repository,
                        reason: "Delta's Time Machine background service or setup helper is not enabled, so Delta cannot automatically disconnect this disk from macOS."
                    )
                    return
                }
                let registeredFingerprint = DeltaAppPreferences.string(
                    for: DeltaAppPreferenceKeys.timeMachineSystemFingerprint,
                    default: ""
                )
                guard
                    let currentFingerprint = currentTimeMachineSystemFingerprint,
                    registeredFingerprint == currentFingerprint
                else {
                    synchronizeTimeMachineSystemRegistration()
                    pendingForceRemovalDestination = ForceRemovalRequest(
                        repository: repository,
                        reason: timeMachineSystemRegistrationError
                            ?? "Delta is refreshing Time Machine system support for this app version and could not automatically disconnect this disk."
                    )
                    return
                }
                timeMachineRemovalFingerprint = registeredFingerprint
            case .removeLocalWithUnverifiedSystemDestination:
                leavesUnverifiedSystemDestination = state?.timeMachineDestinationID != nil
                    || state?.lifecycle == .mounted
            case .removeLocalOnly:
                break
            }
        }
        guard !localOperationIsRunning else {
            alertMessage = "Wait for the current Delta job to finish, then remove this destination."
            return
        }
        localOperationIsRunning = true
        isWorking = true
        activeOperation = ActiveOperation(
            kind: .check,
            repositoryID: repository.id,
            title: "Removing \(repository.name)",
            detail: repository.format == .timeMachine
                ? (timeMachineRemovalFingerprint == nil
                    ? "Deleting reconstructible local cache and configuration"
                    : "Removing the verified disk from Time Machine and deleting local configuration")
                : "Deleting local configuration"
        )
        let secretStore = self.secretStore
        let requiredTimeMachineFingerprint = timeMachineRemovalFingerprint
        let leavesUnverifiedSystemEntry = leavesUnverifiedSystemDestination
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                () -> Result<(cleanupReport: RepositorySecretCleanupReport, localCleanupWarning: String?), Error> in
                do {
                    let referencingProfileNames = try database.fetchProfiles()
                        .filter { $0.repositoryID == repository.id }
                        .map(\.name)
                        .sorted()
                    guard referencingProfileNames.isEmpty else {
                        let prefix = referencingProfileNames.prefix(3).joined(separator: ", ")
                        let remainder = referencingProfileNames.count - min(referencingProfileNames.count, 3)
                        let suffix = remainder > 0 ? " and \(remainder) more" : ""
                        let noun = referencingProfileNames.count == 1 ? "backup profile" : "backup profiles"
                        throw DeltaUIError.message(
                            "Move or delete the \(noun) using this destination before removing it: \(prefix)\(suffix)."
                        )
                    }
                    if let requiredTimeMachineFingerprint {
                        guard TimeMachineSystemRegistrationFingerprint.current()
                            == requiredTimeMachineFingerprint else {
                            throw TimeMachineSystemRegistrationRefreshError
                                .installedComponentsChanged
                        }
                        try Self
                            .verifyTimeMachineSetupHelperReadinessSynchronously()
                        _ = try TimeMachineDestinationManager(
                            database: database
                        ).removeSystemDestinationAndDisconnect(repository)
                    }
                    let recoveryKeyRetention: TimeMachineRecoveryKeyRetention?
                    do {
                        recoveryKeyRetention = try TimeMachineRecoveryKeyRetentionPreparer(
                            secretStore: secretStore
                        ).prepare(repository: repository)
                    } catch {
                        if forceLocalRemoval {
                            recoveryKeyRetention = nil
                        } else {
                            throw error
                        }
                    }
                    try database.deleteRepository(id: repository.id)
                    var localCleanupWarning: String?
                    if repository.format == .timeMachine {
                        do {
                            try TimeMachineRuntimePaths.removeLocalState(repositoryID: repository.id)
                        } catch {
                            localCleanupWarning = SensitiveLogRedactor.redact(error.localizedDescription)
                        }
                    }
                    let retainedRecoveryAccounts = Set(
                        recoveryKeyRetention.map { [$0.retainedAccount] } ?? []
                    )
                    let cleanupReport = RepositorySecretCleaner(secretStore: secretStore).cleanup(
                        repository: repository,
                        preservingAccounts: retainedRecoveryAccounts
                    )
                    let recoveryDetail = recoveryKeyRetention != nil
                        ? " Its encrypted-disk recovery key remains in this Mac's Keychain."
                        : ""
                    let systemEntryDetail = leavesUnverifiedSystemEntry
                        ? " If this disk still appears in macOS Time Machine Settings, remove it there too."
                        : ""
                    if cleanupReport.isFullyCleaned && localCleanupWarning == nil {
                        try? database.appendEvent(
                            EventLog(
                                level: .info,
                                message: "Destination '\(repository.name)' was removed from Delta.\(recoveryDetail)\(systemEntryDetail)"
                            )
                        )
                    } else {
                        var parts = ["Destination '\(repository.name)' was removed from Delta."]
                        if !cleanupReport.isFullyCleaned {
                            parts.append("\(cleanupReport.failures.count) saved password \(cleanupReport.failures.count == 1 ? "item" : "items") could not be removed.")
                        }
                        if let localCleanupWarning {
                            parts.append("Some local cache files could not be deleted yet: \(localCleanupWarning)")
                        }
                        if !systemEntryDetail.isEmpty {
                            parts.append(systemEntryDetail.trimmingCharacters(in: .whitespaces))
                        }
                        try? database.appendEvent(EventLog(level: .warning, message: parts.joined(separator: " ")))
                    }
                    return .success((cleanupReport: cleanupReport, localCleanupWarning: localCleanupWarning))
                } catch {
                    return .failure(error)
                }
            }.value

            localOperationIsRunning = false
            isWorking = false
            activeOperation = nil
            switch result {
            case let .success(outcome):
                var warnings: [String] = []
                if !outcome.cleanupReport.isFullyCleaned, let first = outcome.cleanupReport.failures.first {
                    warnings.append("Destination '\(repository.name)' was removed from Delta, but \(outcome.cleanupReport.failures.count) saved password \(outcome.cleanupReport.failures.count == 1 ? "item" : "items") could not be removed. The first failure was \(first.purpose): \(first.message)")
                }
                if let localCleanupWarning = outcome.localCleanupWarning {
                    warnings.append("Delta removed '\(repository.name)' from its configuration, but could not delete all local cache files yet: \(localCleanupWarning)")
                }
                if !warnings.isEmpty {
                    alertMessage = warnings.joined(separator: " ")
                }
                reload()
                if repository.format == .timeMachine {
                    notifyTimeMachineServiceToReload()
                }
            case let .failure(error):
                invalidateTimeMachineSetupHelperReadiness(
                    for: error,
                    showsPermissions: false
                )
                let redactedMessage = SensitiveLogRedactor.redact(error.localizedDescription)
                if repository.format == .timeMachine, !forceLocalRemoval {
                    pendingForceRemovalDestination = ForceRemovalRequest(
                        repository: repository,
                        reason: redactedMessage
                    )
                } else {
                    alertMessage = redactedMessage
                }
            }
        }
    }
}
