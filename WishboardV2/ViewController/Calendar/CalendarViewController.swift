//
//  CalendarViewController.swift
//  WishboardV2
//
//  Created by gomin on 9/7/24.
//

import Foundation
import UIKit
import Combine
import SafariServices
import Core
import ApplicationLibrary

final class CalendarViewController: UIViewController {
    private var viewModel = CalendarViewModel()
    private var calendarView = CalendarView()
    private var cancellables = Set<AnyCancellable>()
    
    // 첫 진입 시에 로직이 다르기 때문에 플래그 분리
    // 첫 진입 시엔 API 호출 및 오늘날짜 선택
    // 다른 경우에는 API 호출만 진행
    private var isFirstLoad = true
    
    // MARK: - View Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        
        setupUI()
        setupDelegates()
        setupBindings()
        addTargets()
        
        if isFirstLoad {
            fetchDatas()
        }
    }
    
    override func viewWillAppear(_ animated: Bool) {
        self.navigationController?.navigationBar.isHidden = true
        self.tabBarController?.tabBar.isHidden = true
        super.viewWillAppear(animated)
        AnalyticsManager.shared.log(.screenView(name: .calendar))
        
        if isFirstLoad {return}
        Task {
            // 알림 리스트 조회 동안, 캘린더 아래 영역에만 로딩뷰 노출
            calendarView.showLoading()
            defer { calendarView.hideLoading() }

            do {
                viewModel.updateCalendarDays()
                try await viewModel.fetchAlarms()
            } catch {
                throw error
            }
        }
    }
    
    private func setupUI() {
        view.backgroundColor = .white
        
        self.view.addSubview(calendarView)
        calendarView.snp.makeConstraints { make in
            make.top.equalTo(self.view.safeAreaLayoutGuide)
            make.horizontalEdges.bottom.equalToSuperview()
        }
    }
    
    private func fetchDatas() {
        Task {
            // 첫 진입 시에도 동일하게, 캘린더 아래 영역에만 로딩뷰 노출
            calendarView.showLoading()
            defer { calendarView.hideLoading() }

            do {
                viewModel.updateCalendarDays()
                try await viewModel.fetchAlarms()
                self.isFirstLoad = false
                // 첫 진입 시 오늘날짜 선택
                DispatchQueue.main.async {
                    self.selectToday()
                }
            } catch {
                // 첫 진입 시 오늘날짜 선택
                DispatchQueue.main.async {
                    self.selectToday()
                }
                throw error
            }
        }
    }
    
    private func setupDelegates() {
        self.setupCollectionView()
        self.setupTableView()
    }
    
    private func setupCollectionView() {
        calendarView.collectionView.delegate = self
        calendarView.collectionView.dataSource = self
        calendarView.collectionView.register(CalendarCell.self, forCellWithReuseIdentifier: CalendarCell.identifier)
    }

    private func setupTableView() {
        calendarView.tableView.delegate = self
        calendarView.tableView.dataSource = self
        calendarView.tableView.register(UITableViewCell.self, forCellReuseIdentifier: "AlarmCell")
    }
    
    private func setupBindings() {
        viewModel.$currentMonth
            .receive(on: RunLoop.main)
            .sink { [weak self] newMonth in
                let dateFormatter = DateFormatter()
                dateFormatter.dateFormat = "MMMM yyyy"
                self?.calendarView.monthLabel.text = dateFormatter.string(from: newMonth)
                self?.calendarView.collectionView.reloadData()
            }
            .store(in: &cancellables)

        viewModel.$selectedAlarms
            .receive(on: RunLoop.main)
            .sink { [weak self] alarms in
                DispatchQueue.main.async {
                    self?.calendarView.setEmptyView(isHidden: !(alarms.isEmpty))
                    self?.calendarView.tableView.reloadData()
                    self?.updateTableViewHeight()
               }
            }
            .store(in: &cancellables)
        
        viewModel.$days
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.calendarView.collectionView.reloadData()
            }
            .store(in: &cancellables)
        
        viewModel.$alarms
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.calendarView.collectionView.reloadData()
            }
            .store(in: &cancellables)
    }
    
    private func addTargets() {
        calendarView.quitButton.addTarget(self, action: #selector(quitCalenderView), for: .touchUpInside)
        setupSwipeGesture()
    }
    
    @objc private func quitCalenderView() {
        UIDevice.vibrate()
        self.dismiss(animated: true)
    }
    
    private func selectToday() {
        var koreanCalendar = Calendar.current
        koreanCalendar.timeZone = TimeZone(identifier: "Asia/Seoul")!

        let today = koreanCalendar.startOfDay(for: Date())
        
        // 현재 달의 days 배열에서 오늘 날짜의 index 찾기
        if let todayIndex = viewModel.days.firstIndex(where: {
            guard let date = $0 else { return false }
            return koreanCalendar.isDate(date, inSameDayAs: today)
        }) {
            viewModel.selectDate(today) // 오늘 날짜 선택
            let indexPath = IndexPath(item: todayIndex, section: 0)
            
            // indexPath가 collectionView의 범위 내에 있는지 확인
            let numberOfItems = calendarView.collectionView.numberOfItems(inSection: 0)
            if todayIndex < numberOfItems {
                calendarView.collectionView.reloadItems(at: [indexPath]) // 선택된 셀 업데이트
            } else {
                // index가 범위 초과인 경우
                print("🚨 todayIndex(\(todayIndex)) is out of bounds: numberOfItems = \(numberOfItems)")
                calendarView.collectionView.reloadData() // 전체 reload로 대체
            }
            
            calendarView.configureSelectedLabel(today) // 상단 라벨도 업데이트
        }
    }
    
    private func updateTableViewHeight() {
        calendarView.tableView.snp.updateConstraints { make in
            make.height.equalTo(calendarView.tableView.contentSize.height)
        }
    }
}

// MARK: - UICollectionViewDataSource & UICollectionViewDelegate
extension CalendarViewController: UICollectionViewDataSource, UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return viewModel.days.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        // dequeue 로 받은 셀만 돌려줍니다. 직접 만든 셀은 UIKit 검증에서 걸려 크래시가 납니다.
        let dequeued = collectionView.dequeueReusableCell(withReuseIdentifier: CalendarCell.identifier, for: indexPath)
        guard let cell = dequeued as? CalendarCell,
              viewModel.days.indices.contains(indexPath.item) else {
            return dequeued
        }

        if let date = viewModel.days[indexPath.item] {
            let isSelected = viewModel.selectedDate != nil && Calendar.current.isDate(viewModel.selectedDate!, inSameDayAs: date)
            let hasAlarm = viewModel.alarms[date] != nil
            let day = Calendar.current.component(.day, from: date)
            let isCurrentMonth = Calendar.current.isDate(date, equalTo: viewModel.currentMonth, toGranularity: .month)
            let isToday = Calendar.current.isDate(date, inSameDayAs: Date())

            cell.configure(day: day, hasAlarm: hasAlarm, isSelected: isSelected, isCurrentMonth: isCurrentMonth, isToday: isToday)
        } else {
            cell.configure(day: 0, hasAlarm: false, isSelected: false, isCurrentMonth: false, isToday: false) // 빈 칸 처리
        }
        
        return cell
    }
    
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard viewModel.days.indices.contains(indexPath.item),
              let selectedDate = viewModel.days[indexPath.item] else { return }
        
        // 현재 달이 아니라면 날짜 선택X
        let isCurrentMonth = Calendar.current.isDate(selectedDate, equalTo: viewModel.currentMonth, toGranularity: .month)
        if !isCurrentMonth { return }
        
        UIDevice.vibrate()
        let previousSelectedIndex = viewModel.days.firstIndex(where: {
            if let selected = viewModel.selectedDate {
                return Calendar.current.isDate(selected, inSameDayAs: $0 ?? Date())
            }
            return false
        })

        viewModel.selectDate(selectedDate)

        var indexPathsToReload: [IndexPath] = [indexPath]
        
        // 기존 선택된 날짜가 있으면 해당 셀도 갱신
        if let previousIndex = previousSelectedIndex {
            let previousIndexPath = IndexPath(item: previousIndex, section: 0)
            indexPathsToReload.append(previousIndexPath)
        }

        collectionView.reloadItems(at: indexPathsToReload)
        
        calendarView.configureSelectedLabel(selectedDate)
    }
}

// MARK: - UITableViewDataSource & UITableViewDelegate
extension CalendarViewController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return viewModel.selectedAlarms.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        // dequeue 로 받은 셀만 돌려줍니다. 직접 만든 셀은 UIKit 검증에서 걸려 크래시가 납니다.
        let dequeued = tableView.dequeueReusableCell(withIdentifier: NoticeTableViewCell.reuseIdentifier, for: indexPath)
        guard let cell = dequeued as? NoticeTableViewCell,
              viewModel.selectedAlarms.indices.contains(indexPath.row) else {
            return dequeued
        }
        cell.configureCalendarAlarm(with: viewModel.selectedAlarms[indexPath.row])
        
        DispatchQueue.main.async {
            self.updateTableViewHeight()
        }
        cell.selectionStyle = .none
        return cell
    }
    
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return 112
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        UIDevice.vibrate()
        guard viewModel.selectedAlarms.indices.contains(indexPath.row) else { return }
        let item = viewModel.selectedAlarms[indexPath.row]
        let detailViewController = ItemDetailViewController(id: item.id)
        navigationController?.pushViewController(detailViewController, animated: true)
    }
}

// MARK: - Swipe Gesture
extension CalendarViewController: UIGestureRecognizerDelegate {
    func setupSwipeGesture() {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleCalendarPan(_:)))
        pan.delegate = self
        calendarView.collectionView.addGestureRecognizer(pan)
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let velocity = pan.velocity(in: gestureRecognizer.view)
        return abs(velocity.x) > abs(velocity.y)
    }

    @objc private func handleCalendarPan(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: calendarView.collectionView)
        let velocity = gesture.velocity(in: calendarView.collectionView)
        let cv = calendarView.collectionView

        switch gesture.state {
        case .changed:
            cv.transform = CGAffineTransform(translationX: translation.x, y: 0)

        case .ended, .cancelled:
            let width = cv.bounds.width
            let shouldCommit = gesture.state == .ended
                && (abs(velocity.x) > 300 || abs(translation.x) > width * 0.3)

            if shouldCommit {
                let goingLeft = velocity.x < 0 || (abs(velocity.x) < 50 && translation.x < 0)

                guard let snapshot = cv.snapshotView(afterScreenUpdates: false) else {
                    cv.transform = .identity
                    return
                }
                snapshot.frame = cv.frame
                snapshot.transform = cv.transform
                cv.superview?.insertSubview(snapshot, aboveSubview: cv)

                let incomingX: CGFloat = goingLeft ? width : -width
                cv.transform = CGAffineTransform(translationX: incomingX, y: 0)

                if goingLeft {
                    viewModel.moveToNextMonth()
                } else {
                    viewModel.moveToPreviousMonth()
                }
                viewModel.updateCalendarDays()

                let outgoingX: CGFloat = goingLeft ? -width : width
                UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseInOut]) {
                    snapshot.transform = CGAffineTransform(translationX: outgoingX, y: 0)
                    cv.transform = .identity
                } completion: { _ in
                    snapshot.removeFromSuperview()
                }

            } else {
                UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut]) {
                    cv.transform = .identity
                }
            }

        default:
            break
        }
    }
}
