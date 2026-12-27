//
//  MyPageView.swift
//  WishboardV2
//
//  Created by gomin on 8/24/24.
//

import Foundation
import UIKit
import Core

protocol MypageViewDelegate: AnyObject {
    func didSelectSetting(at indexPath: IndexPath)
    func pushStateStatusChanged(isOn: Bool)
    func usageConsentChanged(isOn: Bool)
}

final class MypageView: UIView {
    
    private let toolBar = BaseToolBar()
    let tableView = UITableView(frame: .zero, style: .grouped)
    public let refreshControl = UIRefreshControl()
    
    weak var delegate: MypageViewDelegate?
    private var settings: [Setting] = []
    private var user: User?
    private var membership: SubscriptionStore.MembershipState = .stored
    public var moveModifyProfile: (() -> Void)?
    /// 프로필 이미지를 탭했을 때. 등록된 이미지가 있을 때만 불립니다.
    public var showProfileImageDetail: ((String) -> Void)?
    public var refreshAction: (() -> Void)?
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
        setupRefreshControl()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
        setupRefreshControl()
    }
    
    private func setupView() {
        addSubview(toolBar)
        
        tableView.register(SettingTableViewCell.self, forCellReuseIdentifier: SettingTableViewCell.identifier)
        tableView.backgroundColor = .white
        tableView.dataSource = self
        tableView.delegate = self
        tableView.separatorStyle = .none
        tableView.showsVerticalScrollIndicator = false
        tableView.contentInset.bottom = 30
        addSubview(tableView)
        
        toolBar.configure(title: "마이페이지")
        
        tableView.snp.makeConstraints { make in
            make.top.equalTo(toolBar.snp.bottom)
            make.horizontalEdges.bottom.equalToSuperview()
        }
    }
    
    func updateProfile(with user: User) {
        self.user = user
        tableView.reloadSections(IndexSet(integer: 0), with: .automatic)
    }

    /// 프로필 딱지를 구독 상태에 맞춥니다.
    func updateMembership(_ membership: SubscriptionStore.MembershipState) {
        guard self.membership != membership else { return }
        self.membership = membership
        tableView.reloadSections(IndexSet(integer: 0), with: .none)
    }
    
    func updateSettings(with settings: [Setting]) {
        self.settings = settings
        tableView.reloadData()
    }
    
    private func setupRefreshControl() {
        refreshControl.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        tableView.refreshControl = refreshControl
    }
    
    @objc private func handleRefresh() {
        self.refreshAction?()
    }
}

// MARK: - UITableViewDataSource, UITableViewDelegate
extension MypageView: UITableViewDataSource, UITableViewDelegate {
    func numberOfSections(in tableView: UITableView) -> Int {
        return 1 // 설정 항목들을 포함하는 하나의 섹션
    }
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return settings.count
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        // dequeue 로 받은 셀만 돌려줍니다. 직접 만든 셀은 UIKit 검증에서 걸려 크래시가 납니다.
        let dequeued = tableView.dequeueReusableCell(withIdentifier: SettingTableViewCell.identifier, for: indexPath)
        guard let cell = dequeued as? SettingTableViewCell,
              settings.indices.contains(indexPath.row) else {
            return dequeued
        }
        let setting = settings[indexPath.row]
        cell.configure(with: setting)
        
        // 스위치가 둘이라 어느 메뉴인지 보고 보냅니다. 예전에는 무조건 알림 설정으로
        // 보냈는데, 그대로 두면 이용 기록 토글을 올렸을 때 푸시 설정이 바뀝니다.
        cell.switchChangedAction = { [weak self] isOn in
            switch setting.id {
            case .pushNotification:
                self?.delegate?.pushStateStatusChanged(isOn: isOn)
            case .usageConsent:
                self?.delegate?.usageConsentChanged(isOn: isOn)
            default:
                break
            }
        }
        
        // 알림설정, 버전정보는 선택이벤트 X
        cell.selectionStyle = setting.type.isSelectable ? .default : .none

        return cell
    }
    
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        guard settings.indices.contains(indexPath.row) else { return 54 }
        // 묶음이 끝나는 줄은 아래에 구분선이 붙어 그만큼 높습니다.
        return settings[indexPath.row].type.showsDivider ? 54 + 6 : 54
    }
    
    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard let user = user else { return nil }
        let headerView = ProfileHeaderView()
        headerView.configure(with: user, membership: membership)
        
        headerView.moveModifyProfile = { [weak self] in
            self?.moveModifyProfile?()
        }
        headerView.showProfileImageDetail = { [weak self] url in
            self?.showProfileImageDetail?(url)
        }
        
        return headerView
    }
    
    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        return 148 // 프로필 헤더뷰의 높이
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        delegate?.didSelectSetting(at: indexPath)
        tableView.deselectRow(at: indexPath, animated: true)
    }
}
