# frozen_string_literal: true

require 'spec_helper'

describe 'sssd::base_config' do
  def rhel10?
    facts[:os]['family'] == 'RedHat' &&
      facts[:os]['release']['major'] == '10'
  end

  def ubuntu26?
    facts[:os]['name'] == 'Ubuntu' &&
      facts[:os]['release']['major'] == '26.04'
  end

  def sles15?
    facts[:os]['name'] == 'SLES' &&
      facts[:os]['release']['major'] == '15'
  end

  def sles16?
    facts[:os]['name'] == 'SLES' &&
      facts[:os]['release']['major'] == '16'
  end

  # Debian 13's sssd.service resets /etc/sssd to root:root and adds group read at every start
  def debian13?
    facts[:os]['name'] == 'Debian' &&
      facts[:os]['release']['major'] == '13'
  end

  def expected_group
    (rhel10? || ubuntu26? || sles15? || sles16?) ? 'sssd' : 'root'
  end

  def expected_dir_mode
    (rhel10? || ubuntu26? || sles15? || sles16? || debian13?) ? '0750' : '0600'
  end

  def expected_file_mode
    (rhel10? || ubuntu26? || sles15? || sles16? || debian13?) ? '0640' : '0600'
  end

  def expected_pki_mode
    if rhel10? || sles16? || debian13?
      '0750'
    elsif ubuntu26? || sles15?
      '0751'
    else
      '0711'
    end
  end

  # FacterDB has no SLES 16 factset yet, so derive one from SLES 15
  sles16_facts = on_supported_os(supported_os: [{ 'operatingsystem' => 'SLES', 'operatingsystemrelease' => ['15'] }]).to_h do |os, os_facts|
    release = { 'major' => '16', 'minor' => '0', 'full' => '16.0' }
    [os.sub('15', '16'), os_facts.merge(os: os_facts[:os].merge('release' => release))]
  end

  on_supported_os.merge(sles16_facts).each do |os, os_facts|
    context "on #{os}" do
      let(:facts) { os_facts }

      describe 'with defaults' do
        it { is_expected.to compile }
        it { is_expected.to contain_file('/etc/sssd') }
        it { is_expected.to contain_file('/etc/sssd/pki') }
        it { is_expected.to contain_file('/etc/sssd/conf.d') }
        it { is_expected.to contain_sssd__config('/etc/sssd/sssd.conf') }

        it {
          is_expected.to contain_file('/etc/sssd')
            .with_owner('root')
            .with_group(expected_group)
            .with_mode(expected_dir_mode)
        }

        it {
          is_expected.to contain_file('/etc/sssd/pki')
            .with_owner('root')
            .with_group(expected_group)
            .with_mode(expected_pki_mode)
        }

        it {
          is_expected.to contain_file('/etc/sssd/sssd.conf')
            .with_owner('root')
            .with_group(expected_group)
            .with_mode(expected_file_mode)
        }
      end

      describe 'without managed config' do
        let(:params) do
          {
            'config_manage' => false,
          }
        end

        it { is_expected.to compile }
        it { is_expected.to have_file_resource_count(0) }
        it { is_expected.to have_sssd__config_resource_count(0) }
      end

      describe 'with args to manage everything' do
        let(:params) do
          {
            'config_manage' => true,
            'main_config_dir' => '/tmp',
            'main_pki_dir' => '/tmp/pki',
            'main_config_file' => '/tmp/test.conf',
            'config_d_location' => '/tmp/example',
            'purge_unmanaged_conf_d' => true,
            'pki_owner' => 'pki',
            'pki_group' => 'pki',
            'pki_mode' => '0711',
            'config_owner' => 'sssd',
            'config_group' => 'sssd',
            'config_mode' => '0755',
            'main_config' => { 'sssd' => { 'services' => ['pam'] } },
            'advanced_permissions' => false,
          }
        end

        it { is_expected.to compile }
        it { is_expected.to have_file_resource_count(4) }
        it { is_expected.to have_sssd__config_resource_count(1) }

        it {
          is_expected.to contain_file('/tmp')
            .with_owner('sssd')
            .with_group('sssd')
            .with_mode('0755')
        }

        it {
          is_expected.to contain_file('/tmp/pki')
            .with_owner('pki')
            .with_group('pki')
            .with_mode('0711')
        }

        it {
          is_expected.to contain_file('/tmp/example/')
            .with_owner('sssd')
            .with_group('sssd')
            .with_mode('0755')
            .with_recurse(true)
            .with_purge(true)
        }

        it {
          is_expected.to contain_sssd__config('/tmp/test.conf')
            .with_owner('sssd')
            .with_group('sssd')
            .with_mode('0755')
            .with_stanzas({ 'sssd' => { 'services' => ['pam'] } })
        }
      end

      describe 'with minimal args' do
        let(:params) do
          {
            'purge_unmanaged_conf_d' => false,
            'main_config' => { 'sssd' => { 'services' => ['pam'] } },
          }
        end

        it { is_expected.to compile }
        it { is_expected.to have_file_resource_count(4) }
        it { is_expected.to have_sssd__config_resource_count(1) }

        it {
          is_expected.to contain_file('/etc/sssd/conf.d/')
            .with_owner('root')
            .with_group(expected_group)
            .with_mode(expected_dir_mode)
            .with_recurse(false)
            .with_purge(false)
        }

        it {
          is_expected.to contain_sssd__config('/etc/sssd/sssd.conf')
            .with_owner('root')
            .with_group(expected_group)
            .with_mode(expected_file_mode)
            .with_stanzas({ 'sssd' => { 'services' => ['pam'] } })
        }
      end

      describe 'with extra configs' do
        let(:params) do
          {
            'main_config' => { 'sssd' => { 'domains' => ['example'] } },
            'configs' =>
              {
                'pam' =>
                  {
                    'stanzas' => { 'sssd' => { 'services' => ['pam'] } },
                  },
                'nss' =>
                  {
                    'stanzas' => { 'sssd' => { 'services' => 'nss' } },
                    'order' => 30,
                  },
                'enable debug' =>
                  {
                    'stanzas' => { 'nss' => { 'debug' => 0 } },
                  },
              },
          }
        end

        it { is_expected.to compile }
        it { is_expected.to have_sssd__config_resource_count(4) }

        it {
          is_expected.to contain_sssd__config('/etc/sssd/sssd.conf')
            .with_owner('root')
            .with_group(expected_group)
            .with_mode(expected_file_mode)
            .with_stanzas({ 'sssd' => { 'domains' => ['example'] } })
        }

        it {
          is_expected.to contain_sssd__config('pam')
            .with_owner('root')
            .with_group(expected_group)
            .with_mode(expected_file_mode)
            .with_stanzas({ 'sssd' => { 'services' => ['pam'] } })
        }

        it {
          is_expected.to contain_sssd__config('nss')
            .with_owner('root')
            .with_group(expected_group)
            .with_mode(expected_file_mode)
            .with_stanzas({ 'sssd' => { 'services' => 'nss' } })
            .with_order(30)
        }

        it {
          is_expected.to contain_sssd__config('enable debug')
            .with_owner('root')
            .with_group(expected_group)
            .with_mode(expected_file_mode)
            .with_stanzas({ 'nss' => { 'debug' => 0 } })
        }
      end

      describe 'with advanced permissions' do
        let(:params) do
          {
            'advanced_permissions' => true,
            'configs' =>
              {
                'pam' =>
                  {
                    'stanzas' => { 'sssd' => { 'services' => ['pam'] } },
                  },
              },
          }
        end

        let(:advanced_group) { debian13? ? 'root' : 'sssd' }

        it {
          is_expected.to contain_file('/etc/sssd')
            .with_owner('root')
            .with_group(advanced_group)
            .with_mode('0750')
        }

        it {
          is_expected.to contain_file('/etc/sssd/conf.d')
            .with_owner('root')
            .with_group(advanced_group)
            .with_mode('0750')
        }

        it {
          is_expected.to contain_file('/etc/sssd/sssd.conf')
            .with_owner('root')
            .with_group(advanced_group)
            .with_mode('0640')
        }

        it {
          is_expected.to contain_sssd__config('pam')
            .with_owner('root')
            .with_group(advanced_group)
            .with_mode('0640')
            .with_stanzas({ 'sssd' => { 'services' => ['pam'] } })
        }
      end
    end
  end
end
