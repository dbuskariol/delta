import DeltaCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: DeltaAppModel
    @EnvironmentObject private var softwareUpdateController: SoftwareUpdateController
    @State private var isPresentingDestinationSheet = false

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                VStack(spacing: 3) {
                    ForEach(primarySections) { section in
                        sidebarButton(section)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.top, 8)

                Spacer(minLength: 12)

                Divider()
                sidebarButton(.settings)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 9)
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 248, max: 280)
        } detail: {
            switch model.selectedSection {
            case .dashboard:
                DashboardView(onAddDestination: presentDestinationEditor)
            case .backups:
                BackupsView(onAddDestination: presentDestinationEditor)
            case .destinations:
                DestinationsView(isPresentingDestinationSheet: $isPresentingDestinationSheet)
            case .restore:
                RestoreView(onAddDestination: presentDestinationEditor)
            case .activity:
                ActivityView()
            case .settings:
                SettingsView()
            }
        }
        .background(DeltaTheme.background)
        .onChange(of: model.selectedSection) { _, section in
            model.reload()
            if section == .settings {
                model.refreshSystemState(force: true)
            }
        }
        .onChange(of: model.softwareUpdateReadiness) { _, _ in
            softwareUpdateController.applicationSafetyDidChange()
        }
        .onAppear {
            softwareUpdateController.applicationSafetyDidChange()
        }
        .alert("Delta", isPresented: alertBinding) {
            Button("OK") {
                model.alertMessage = nil
            }
        } message: {
            Text(model.alertMessage ?? "")
        }
    }

    private var alertBinding: Binding<Bool> {
        Binding(
            get: { model.alertMessage != nil },
            set: { isPresented in
                if !isPresented {
                    model.alertMessage = nil
                }
            }
        )
    }

    private var primarySections: [DeltaAppModel.Section] {
        DeltaAppModel.Section.allCases.filter { $0 != .settings }
    }

    private func sidebarButton(_ section: DeltaAppModel.Section) -> some View {
        let isSelected = model.selectedSection == section
        return Button {
            model.selectedSection = section
        } label: {
            HStack(spacing: 8) {
                Image(systemName: section.symbol)
                    .frame(width: 17)
                Text(section.rawValue)
                    .lineLimit(1)
                Spacer(minLength: 4)
            }
            .font(.body)
            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .background(
                isSelected ? Color.accentColor : .clear,
                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func presentDestinationEditor() {
        model.selectedSection = .destinations
        isPresentingDestinationSheet = true
    }
}
