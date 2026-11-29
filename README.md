# commerce-scenario-based-study

신설 커머스 자회사의 첫 백엔드·인프라 엔지니어라는 가상 시나리오에서, 서비스 구축부터 트래픽 성장까지의 기술 문제를 직접 해결하며 기록하는 학습 프로젝트입니다.

요구사항, 기술 선택 근거, 실험 결과와 회고는 [Notion 프로젝트 페이지](https://extreme-shallot-9e3.notion.site/commerce-scenario-based-study-42718ca7876a80ea9cb7c08e7530a400)에 정리합니다. 이 저장소는 코드와 실행 방법을 관리합니다.

## 기술 스택

- Kotlin 2.4.21
- Spring Boot 4.2.0 (Web MVC, Actuator)
- Java 25 (Amazon Corretto)
- Gradle 9.9.2 (Kotlin DSL)

## 실행

JDK 25가 필요합니다. Gradle toolchain이 로컬에 설치된 JDK 25를 찾아 사용합니다.

```bash
./gradlew test      # 테스트
./gradlew bootRun   # 로컬 실행 (http://localhost:8080)
```

## 엔드포인트

| Method | Path | 응답 |
| --- | --- | --- |
| GET | `/` | `Hello World` (text/plain) |
| GET | `/actuator/health` | 애플리케이션 상태 (`{"status":"UP"}`) |

Actuator는 `health`만 노출합니다.

## 브랜치 전략

- `main`: 배포 기준 브랜치
- `develop`: 개발 통합 브랜치 (기본 브랜치)
- 기능 브랜치는 `develop`에서 분기하고, `develop` 대상 PR을 Squash merge합니다.

## dev CI/CD

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/dev-cicd-dark.png">
  <img src="docs/dev-cicd.png" alt="develop 대상 PR의 CI 테스트부터 GitHub OIDC 인증, S3와 SSM을 통한 EC2 배포, 상태 확인 및 롤백까지의 흐름">
</picture>

`develop` 대상 PR은 [CI](.github/workflows/ci.yml)의 `test` 검사를 통과해야 합니다. Squash merge 이후 [CD](.github/workflows/cd.yml)가 dev 서버에 배포합니다.
README만 바뀌어도 `develop`에 머지하면 CD가 실행되며, 중지된 EC2는 배포 과정에서 자동으로 시작합니다.

다이어그램은 [stack-diagram](https://github.com/caru-ini/stack-diagram)으로 만들었습니다. 아이콘은 AWS Architecture Icons, SVGL, Devicon, Lucide를 사용했습니다.
